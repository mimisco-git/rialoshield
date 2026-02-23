// src/blockchain.js
const { ethers } = require("ethers");
require("dotenv").config();

const ABI = [
  "function buyPolicy(uint8 policyType, string eventId, uint256 triggerValue, uint256 windowDays) payable returns (uint256)",
  "function triggerPayout(uint256 policyId)",
  "function expirePolicy(uint256 policyId)",
  "function cancelPolicy(uint256 policyId)",
  "function getPolicy(uint256 policyId) view returns (tuple(uint256 id, address holder, uint8 policyType, uint8 status, uint256 premium, uint256 coverageAmount, string eventId, uint256 triggerValue, uint256 windowEnd, uint256 createdAt, uint256 paidOutAt))",
  "function getUserPolicies(address user) view returns (uint256[])",
  "function getPool(uint8 policyType) view returns (tuple(uint8 policyType, uint256 totalPremiums, uint256 totalReserve, uint256 activePolicies, uint256 totalPayouts))",
  "function policyCount() view returns (uint256)",
  "event PolicyCreated(uint256 indexed policyId, address indexed holder, uint8 policyType, string eventId, uint256 premium, uint256 coverageAmount, uint256 windowEnd)",
  "event PolicyTriggered(uint256 indexed policyId, address indexed holder, uint256 payout)",
];

const POLICY_TYPES  = ["FLIGHT_DELAY", "WEATHER", "PRICE_DROP"];
const POLICY_STATUS = ["ACTIVE", "PAID_OUT", "EXPIRED", "CANCELLED"];

let provider, oracleSigner, contract;

function init() {
  provider = new ethers.JsonRpcProvider(process.env.RIALO_RPC_URL);
  oracleSigner = new ethers.Wallet(process.env.ORACLE_PRIVATE_KEY, provider);
  contract = new ethers.Contract(process.env.CONTRACT_ADDRESS, ABI, oracleSigner);
  console.log("✅ Blockchain connected");
}

async function getPolicy(policyId) {
  const p = await contract.getPolicy(policyId);
  return {
    id: p.id.toString(),
    holder: p.holder,
    policyType: POLICY_TYPES[p.policyType],
    status: POLICY_STATUS[p.status],
    premium: ethers.formatEther(p.premium),
    coverageAmount: ethers.formatEther(p.coverageAmount),
    eventId: p.eventId,
    triggerValue: p.triggerValue.toString(),
    windowEnd: new Date(Number(p.windowEnd) * 1000).toISOString(),
    createdAt: new Date(Number(p.createdAt) * 1000).toISOString(),
  };
}

async function getUserPolicies(address) {
  const ids = await contract.getUserPolicies(address);
  return Promise.all(ids.map(id => getPolicy(id.toString())));
}

async function getPool(policyTypeIndex) {
  const pool = await contract.getPool(policyTypeIndex);
  return {
    policyType: POLICY_TYPES[policyTypeIndex],
    totalPremiums: ethers.formatEther(pool.totalPremiums),
    totalReserve: ethers.formatEther(pool.totalReserve),
    activePolicies: pool.activePolicies.toString(),
    totalPayouts: ethers.formatEther(pool.totalPayouts),
  };
}

async function triggerPayout(policyId) {
  const tx = await contract.triggerPayout(policyId);
  const receipt = await tx.wait();
  return { txHash: receipt.hash };
}

async function getPolicyCount() {
  const count = await contract.policyCount();
  return count.toString();
}

module.exports = { init, getPolicy, getUserPolicies, getPool, triggerPayout, getPolicyCount };
