const axios = require("axios");
const cron = require("node-cron");
const bc = require("./blockchain");
require("dotenv").config();

async function checkPriceDrop(tokenId) {
  try {
    const res = await axios.get(`${process.env.COINGECKO_BASE_URL}/simple/price`, {
      params: { ids: tokenId.toLowerCase(), vs_currencies: "usd", include_24hr_change: true },
    });
    const data = res.data[tokenId.toLowerCase()];
    if (!data) return null;
    return { token: tokenId, currentPrice: data.usd, change24h: data.usd_24h_change };
  } catch (err) {
    console.error("Price API error:", err.message);
    return null;
  }
}

async function runOracleCycle() {
  console.log("🔄 Oracle cycle:", new Date().toISOString());
  try {
    const count = parseInt(await bc.getPolicyCount());
    for (let i = 1; i <= count; i++) {
      try {
        const policy = await bc.getPolicy(i);
        if (policy.status !== "ACTIVE") continue;
        console.log(`  Checking policy #${i} — ${policy.policyType}`);
      } catch (err) {
        console.error(`  Error on policy #${i}:`, err.message);
      }
    }
  } catch (err) {
    console.error("Oracle error:", err.message);
  }
}

function startOracle() {
  console.log("🔮 Oracle started");
  runOracleCycle();
  cron.schedule("*/15 * * * *", runOracleCycle);
}

module.exports = { startOracle, checkPriceDrop };
