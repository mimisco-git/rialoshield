// src/oracle.js
// This is the heart of RialoShield — the oracle that watches real-world events
// On Rialo, this logic can run NATIVELY onchain via Rialo's real-world API access
// For now we run it as a Node.js cron job that calls the oracle wallet

const axios = require("axios");
const cron = require("node-cron");
const bc = require("./blockchain");
require("dotenv").config();

// ─── FLIGHT DELAY CHECK ────────────────────────────────────────
async function checkFlightDelay(flightNumber) {
  try {
    const res = await axios.get(`http://api.aviationstack.com/v1/flights`, {
      params: {
        access_key: process.env.AVIATIONSTACK_API_KEY,
        flight_iata: flightNumber,
      },
    });
    const flight = res.data?.data?.[0];
    if (!flight) return null;

    const scheduledDep = new Date(flight.departure.scheduled);
    const actualDep    = new Date(flight.departure.actual || flight.departure.estimated);
    const delayMins    = Math.max(0, (actualDep - scheduledDep) / 60000);

    return {
      flightNumber,
      delayMinutes: Math.round(delayMins),
      status: flight.flight_status,
    };
  } catch (err) {
    console.error("Flight API error:", err.message);
    return null;
  }
}

// ─── WEATHER / RAINFALL CHECK ──────────────────────────────────
async function checkRainfall(city, days = 7) {
  try {
    const res = await axios.get(
      `https://api.openweathermap.org/data/2.5/forecast`,
      {
        params: {
          q: city,
          appid: process.env.OPENWEATHER_API_KEY,
          units: "metric",
        },
      }
    );

    // Sum rainfall over forecast period
    const totalRain = res.data.list
      .slice(0, days * 8)  // 8 data points per day (3hr intervals)
      .reduce((sum, item) => sum + (item.rain?.["3h"] || 0), 0);

    return {
      city,
      totalRainfallMm: Math.round(totalRain * 10) / 10,
      forecastDays: days,
    };
  } catch (err) {
    console.error("Weather API error:", err.message);
    return null;
  }
}

// ─── PRICE DROP CHECK ──────────────────────────────────────────
async function checkPriceDrop(tokenId, windowDays = 7) {
  try {
    const res = await axios.get(
      `${process.env.COINGECKO_BASE_URL}/simple/price`,
      {
        params: {
          ids: tokenId.toLowerCase(),
          vs_currencies: "usd",
          include_24hr_change: true,
        },
      }
    );

    const data = res.data[tokenId.toLowerCase()];
    if (!data) return null;

    return {
      token: tokenId,
      currentPrice: data.usd,
      change24h: data.usd_24h_change,
    };
  } catch (err) {
    console.error("Price API error:", err.message);
    return null;
  }
}

// ─── EVALUATE POLICY ───────────────────────────────────────────
async function evaluatePolicy(policy) {
  console.log(`🔍 Evaluating policy #${policy.id} — ${policy.policyType} — ${policy.eventId}`);

  if (policy.status !== "ACTIVE") return false;
  if (new Date(policy.windowEnd) < new Date()) return false;

  if (policy.policyType === "FLIGHT_DELAY") {
    const data = await checkFlightDelay(policy.eventId);
    if (!data) return false;
    const triggered = data.delayMinutes >= parseInt(policy.triggerValue);
    console.log(`  ✈️  Flight ${policy.eventId}: ${data.delayMinutes}min delay. Trigger: ${policy.triggerValue}min. Payout: ${triggered}`);
    return triggered;
  }

  if (policy.policyType === "WEATHER") {
    const data = await checkRainfall(policy.eventId, 7);
    if (!data) return false;
    const triggered = data.totalRainfallMm < parseInt(policy.triggerValue);
    console.log(`  🌧️  ${policy.eventId}: ${data.totalRainfallMm}mm rain. Trigger: <${policy.triggerValue}mm. Payout: ${triggered}`);
    return triggered;
  }

  if (policy.policyType === "PRICE_DROP") {
    const data = await checkPriceDrop(policy.eventId);
    if (!data) return false;
    const dropPct = Math.abs(Math.min(0, data.change24h));
    const triggered = dropPct >= parseInt(policy.triggerValue);
    console.log(`  📉  ${policy.eventId}: ${dropPct.toFixed(2)}% drop. Trigger: ${policy.triggerValue}%. Payout: ${triggered}`);
    return triggered;
  }

  return false;
}

// ─── RUN ORACLE CYCLE ──────────────────────────────────────────
async function runOracleCycle() {
  console.log("\n🔄 Oracle cycle started:", new Date().toISOString());

  try {
    const count = parseInt(await bc.getPolicyCount());
    if (count === 0) return;

    for (let i = 1; i <= count; i++) {
      try {
        const policy = await bc.getPolicy(i);
        if (policy.status !== "ACTIVE") continue;

        const shouldPayout = await evaluatePolicy(policy);
        if (shouldPayout) {
          console.log(`  💸 Triggering payout for policy #${i}...`);
          const result = await bc.triggerPayout(i);
          console.log(`  ✅ Paid out! Tx: ${result.txHash}`);
        }
      } catch (err) {
        console.error(`  ❌ Error evaluating policy #${i}:`, err.message);
      }
    }
  } catch (err) {
    console.error("Oracle cycle error:", err.message);
  }

  console.log("🔄 Oracle cycle complete\n");
}

// ─── START ORACLE ──────────────────────────────────────────────
function startOracle() {
  console.log("🔮 Oracle started — checking policies every 15 minutes");

  // Run immediately on startup
  runOracleCycle();

  // Then every 15 minutes
  cron.schedule("*/15 * * * *", runOracleCycle);
}

module.exports = { startOracle, evaluatePolicy, checkFlightDelay, checkRainfall, checkPriceDrop };
