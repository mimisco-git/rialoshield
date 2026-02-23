// SPDX-License-Identifier: MIT
pragma solidity ^0.8.20;

/**
 * RialoShield — Parametric Insurance on Rialo
 *
 * How it works:
 *  1. Users buy a policy for a specific event (e.g. flight delay, rainfall)
 *  2. Payment is locked in the contract pool
 *  3. Rialo's native real-world API access fetches event data onchain
 *  4. If trigger condition is met → payout fires automatically
 *  5. No claims process. No middlemen. No disputes.
 *
 * Policy Types:
 *  - FLIGHT_DELAY: triggers if flight delayed > X minutes
 *  - WEATHER:      triggers if rainfall < X mm in Y days (crop insurance)
 *  - PRICE_DROP:   triggers if token/asset price drops > X% in Y days
 */
contract RialoShield {

    // ─── ENUMS ──────────────────────────────────────────────
    enum PolicyType  { FLIGHT_DELAY, WEATHER, PRICE_DROP }
    enum PolicyStatus { ACTIVE, PAID_OUT, EXPIRED, CANCELLED }

    // ─── STRUCTS ────────────────────────────────────────────
    struct Policy {
        uint256 id;
        address holder;
        PolicyType policyType;
        PolicyStatus status;

        uint256 premium;         // amount paid (wei)
        uint256 coverageAmount;  // payout amount (wei)

        // Trigger parameters (interpreted per policy type)
        string  eventId;         // e.g. flight number "LH400", city "Lagos", token "ETH"
        uint256 triggerValue;    // e.g. 120 (minutes), 10 (mm rainfall), 20 (% drop)
        uint256 windowEnd;       // unix timestamp: when coverage expires

        uint256 createdAt;
        uint256 paidOutAt;
    }

    struct Pool {
        PolicyType policyType;
        uint256 totalPremiums;    // total premiums collected
        uint256 totalReserve;     // funds available for payouts
        uint256 activePolicies;
        uint256 totalPayouts;
    }

    // ─── STATE ──────────────────────────────────────────────
    uint256 public policyCount;
    address public owner;
    address public oracle;           // Rialo oracle / backend that triggers payouts
    uint256 public platformFeeBps;   // e.g. 500 = 5%

    mapping(uint256 => Policy) public policies;
    mapping(address => uint256[]) public userPolicies;
    mapping(PolicyType => Pool) public pools;

    // Coverage multiplier per type (premium * multiplier = coverage)
    mapping(PolicyType => uint256) public coverageMultiplier;

    // ─── EVENTS ─────────────────────────────────────────────
    event PolicyCreated(
        uint256 indexed policyId,
        address indexed holder,
        PolicyType policyType,
        string eventId,
        uint256 premium,
        uint256 coverageAmount,
        uint256 windowEnd
    );
    event PolicyTriggered(uint256 indexed policyId, address indexed holder, uint256 payout);
    event PolicyExpired(uint256 indexed policyId);
    event PolicyCancelled(uint256 indexed policyId, uint256 refund);
    event PoolFunded(PolicyType policyType, uint256 amount);

    // ─── MODIFIERS ──────────────────────────────────────────
    modifier onlyOwner() {
        require(msg.sender == owner, "Not owner");
        _;
    }

    modifier onlyOracle() {
        require(msg.sender == oracle, "Not oracle");
        _;
    }

    // ─── CONSTRUCTOR ────────────────────────────────────────
    constructor(address _oracle, uint256 _feeBps) {
        owner = msg.sender;
        oracle = _oracle;
        platformFeeBps = _feeBps;

        // Default coverage multipliers (premium × multiplier = payout)
        coverageMultiplier[PolicyType.FLIGHT_DELAY] = 5;   // 5x premium
        coverageMultiplier[PolicyType.WEATHER]       = 8;   // 8x premium
        coverageMultiplier[PolicyType.PRICE_DROP]    = 3;   // 3x premium
    }

    // ─── BUY POLICY ─────────────────────────────────────────
    /**
     * @param policyType   FLIGHT_DELAY=0, WEATHER=1, PRICE_DROP=2
     * @param eventId      flight number / city name / token symbol
     * @param triggerValue threshold that triggers payout
     * @param windowDays   how many days the coverage lasts
     */
    function buyPolicy(
        PolicyType policyType,
        string calldata eventId,
        uint256 triggerValue,
        uint256 windowDays
    ) external payable returns (uint256) {
        require(msg.value > 0, "Premium required");
        require(windowDays >= 1 && windowDays <= 365, "Invalid window");
        require(triggerValue > 0, "Invalid trigger");

        // Check pool has enough reserve to cover potential payout
        uint256 coverage = msg.value * coverageMultiplier[policyType];
        Pool storage pool = pools[policyType];
        require(
            pool.totalReserve >= coverage || owner == msg.sender,
            "Insufficient pool reserve"
        );

        policyCount++;
        uint256 policyId = policyCount;
        uint256 windowEnd = block.timestamp + (windowDays * 1 days);

        // Take platform fee from premium
        uint256 fee = (msg.value * platformFeeBps) / 10000;
        uint256 netPremium = msg.value - fee;

        // Add net premium to pool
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
            windowEnd: windowEnd,
            createdAt: block.timestamp,
            paidOutAt: 0
        });

        userPolicies[msg.sender].push(policyId);

        emit PolicyCreated(policyId, msg.sender, policyType, eventId, msg.value, coverage, windowEnd);
        return policyId;
    }

    // ─── TRIGGER PAYOUT (called by Rialo oracle/backend) ────
    /**
     * Oracle calls this when real-world event data confirms trigger condition met
     * On Rialo, this is called automatically via event-driven execution
     */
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

    // ─── EXPIRE POLICY ──────────────────────────────────────
    function expirePolicy(uint256 policyId) external {
        Policy storage policy = policies[policyId];
        require(policy.status == PolicyStatus.ACTIVE, "Not active");
        require(block.timestamp > policy.windowEnd, "Not yet expired");

        policy.status = PolicyStatus.EXPIRED;
        pools[policy.policyType].activePolicies -= 1;

        emit PolicyExpired(policyId);
    }

    // ─── CANCEL POLICY (partial refund if early) ────────────
    function cancelPolicy(uint256 policyId) external {
        Policy storage policy = policies[policyId];
        require(msg.sender == policy.holder, "Not holder");
        require(policy.status == PolicyStatus.ACTIVE, "Not active");

        policy.status = PolicyStatus.CANCELLED;
        pools[policy.policyType].activePolicies -= 1;

        // Refund 50% of premium if cancelled early
        uint256 timeLeft = policy.windowEnd > block.timestamp
            ? policy.windowEnd - block.timestamp
            : 0;
        uint256 totalWindow = policy.windowEnd - policy.createdAt;
        uint256 refund = (policy.premium * timeLeft) / (totalWindow * 2);

        if (refund > 0 && pools[policy.policyType].totalReserve >= refund) {
            pools[policy.policyType].totalReserve -= refund;
            payable(policy.holder).transfer(refund);
        }

        emit PolicyCancelled(policyId, refund);
    }

    // ─── ADMIN ──────────────────────────────────────────────

    // Fund a pool with reserve capital
    function fundPool(PolicyType policyType) external payable onlyOwner {
        pools[policyType].totalReserve += msg.value;
        emit PoolFunded(policyType, msg.value);
    }

    function setOracle(address _oracle) external onlyOwner {
        oracle = _oracle;
    }

    function setCoverageMultiplier(PolicyType policyType, uint256 multiplier) external onlyOwner {
        require(multiplier >= 2 && multiplier <= 20, "Invalid multiplier");
        coverageMultiplier[policyType] = multiplier;
    }

    function withdrawFees(address to) external onlyOwner {
        // Fees are the difference between totalPremiums and current reserve + payouts
        // Simple: owner can withdraw excess above required reserves
        uint256 balance = address(this).balance;
        uint256 required = pools[PolicyType.FLIGHT_DELAY].totalReserve
                         + pools[PolicyType.WEATHER].totalReserve
                         + pools[PolicyType.PRICE_DROP].totalReserve;
        require(balance > required, "No excess fees");
        payable(to).transfer(balance - required);
    }

    // ─── VIEWS ──────────────────────────────────────────────

    function getPolicy(uint256 policyId) external view returns (Policy memory) {
        return policies[policyId];
    }

    function getUserPolicies(address user) external view returns (uint256[] memory) {
        return userPolicies[user];
    }

    function getPool(PolicyType policyType) external view returns (Pool memory) {
        return pools[policyType];
    }

    function getContractBalance() external view returns (uint256) {
        return address(this).balance;
    }

    receive() external payable {}
}
