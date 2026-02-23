// SPDX-License-Identifier: MIT
pragma solidity ^0.8.20;

contract RialoShield {

    enum PolicyType  { FLIGHT_DELAY, WEATHER, PRICE_DROP }
    enum PolicyStatus { ACTIVE, PAID_OUT, EXPIRED, CANCELLED }

    struct Policy {
        uint256 id;
        address holder;
        PolicyType policyType;
        PolicyStatus status;
        uint256 premium;
        uint256 coverageAmount;
        string  eventId;
        uint256 triggerValue;
        uint256 windowEnd;
        uint256 createdAt;
        uint256 paidOutAt;
    }

    struct Pool {
        PolicyType policyType;
        uint256 totalPremiums;
        uint256 totalReserve;
        uint256 activePolicies;
        uint256 totalPayouts;
    }

    uint256 public policyCount;
    address public owner;
    address public oracle;
    uint256 public platformFeeBps;

    mapping(uint256 => Policy) public policies;
    mapping(address => uint256[]) public userPolicies;
    mapping(PolicyType => Pool) public pools;
    mapping(PolicyType => uint256) public coverageMultiplier;

    event PolicyCreated(uint256 indexed policyId, address indexed holder, PolicyType policyType, string eventId, uint256 premium, uint256 coverageAmount, uint256 windowEnd);
    event PolicyTriggered(uint256 indexed policyId, address indexed holder, uint256 payout);
    event PolicyExpired(uint256 indexed policyId);
    event PolicyCancelled(uint256 indexed policyId, uint256 refund);
    event PoolFunded(PolicyType policyType, uint256 amount);

    modifier onlyOwner() { require(msg.sender == owner, "Not owner"); _; }
    modifier onlyOracle() { require(msg.sender == oracle, "Not oracle"); _; }

    constructor(address _oracle, uint256 _feeBps) {
        owner = msg.sender;
        oracle = _oracle;
        platformFeeBps = _feeBps;
        coverageMultiplier[PolicyType.FLIGHT_DELAY] = 5;
        coverageMultiplier[PolicyType.WEATHER]       = 8;
        coverageMultiplier[PolicyType.PRICE_DROP]    = 3;
    }

    function buyPolicy(
        PolicyType policyType,
        string calldata eventId,
        uint256 triggerValue,
        uint256 windowDays
    ) external payable returns (uint256) {
        require(msg.value > 0, "Premium required");
        require(windowDays >= 1 && windowDays <= 365, "Invalid window");
        require(triggerValue > 0, "Invalid trigger");

        uint256 coverage = msg.value * coverageMultiplier[policyType];
        Pool storage pool = pools[policyType];

        policyCount++;
        uint256 policyId = policyCount;
        uint256 fee = (msg.value * platformFeeBps) / 10000;
        uint256 netPremium = msg.value - fee;

        pool.totalPremiums += netPremium;
        pool.totalReserve  += netPremium;
        pool.activePolicies++;

        policies[policyId] = Policy({
            id: policyId,
            holder: msg.sender,
            policyType: policyType,
            status: PolicyStatus.ACTIVE,
            premium: msg.value,
            coverageAmount: coverage,
            eventId: eventId,
            triggerValue: triggerValue,
            windowEnd: block.timestamp + (windowDays * 1 days),
            createdAt: block.timestamp,
            paidOutAt: 0
        });

        userPolicies[msg.sender].push(policyId);
        emit PolicyCreated(policyId, msg.sender, policyType, eventId, msg.value, coverage, block.timestamp + (windowDays * 1 days));
        return policyId;
    }

    function triggerPayout(uint256 policyId) external onlyOracle {
        Policy storage policy = policies[policyId];
        require(policy.status == PolicyStatus.ACTIVE, "Policy not active");
        require(block.timestamp <= policy.windowEnd, "Policy expired");

        policy.status = PolicyStatus.PAID_OUT;
        policy.paidOutAt = block.timestamp;

        Pool storage pool = pools[policy.policyType];
        require(pool.totalReserve >= policy.coverageAmount, "Pool insufficient");

        pool.totalReserve   -= policy.coverageAmount;
        pool.totalPayouts   += policy.coverageAmount;
        pool.activePolicies -= 1;

        payable(policy.holder).transfer(policy.coverageAmount);
        emit PolicyTriggered(policyId, policy.holder, policy.coverageAmount);
    }

    function expirePolicy(uint256 policyId) external {
        Policy storage policy = policies[policyId];
        require(policy.status == PolicyStatus.ACTIVE, "Not active");
        require(block.timestamp > policy.windowEnd, "Not yet expired");
        policy.status = PolicyStatus.EXPIRED;
        pools[policy.policyType].activePolicies -= 1;
        emit PolicyExpired(policyId);
    }

    function cancelPolicy(uint256 policyId) external {
        Policy storage policy = policies[policyId];
        require(msg.sender == policy.holder, "Not holder");
        require(policy.status == PolicyStatus.ACTIVE, "Not active");
        policy.status = PolicyStatus.CANCELLED;
        pools[policy.policyType].activePolicies -= 1;
        uint256 timeLeft = policy.windowEnd > block.timestamp ? policy.windowEnd - block.timestamp : 0;
        uint256 totalWindow = policy.windowEnd - policy.createdAt;
        uint256 refund = (policy.premium * timeLeft) / (totalWindow * 2);
        if (refund > 0 && pools[policy.policyType].totalReserve >= refund) {
            pools[policy.policyType].totalReserve -= refund;
            payable(policy.holder).transfer(refund);
        }
        emit PolicyCancelled(policyId, refund);
    }

    function fundPool(PolicyType policyType) external payable onlyOwner {
        pools[policyType].totalReserve += msg.value;
        emit PoolFunded(policyType, msg.value);
    }

    function setOracle(address _oracle) external onlyOwner { oracle = _oracle; }

    function getPolicy(uint256 policyId) external view returns (Policy memory) { return policies[policyId]; }
    function getUserPolicies(address user) external view returns (uint256[] memory) { return userPolicies[user]; }
    function getPool(PolicyType policyType) external view returns (Pool memory) { return pools[policyType]; }
    function policyCountView() external view returns (uint256) { return policyCount; }

    receive() external payable {}
}
