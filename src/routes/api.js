const express = require("express");
const router = express.Router();
const bc = require("../blockchain");

router.get("/policy/:id", async (req, res) => {
  try {
    const policy = await bc.getPolicy(req.params.id);
    res.json({ success: true, policy });
  } catch (err) {
    res.status(500).json({ success: false, error: err.message });
  }
});

router.get("/user/:address/policies", async (req, res) => {
  try {
    const policies = await bc.getUserPolicies(req.params.address);
    res.json({ success: true, policies });
  } catch (err) {
    res.status(500).json({ success: false, error: err.message });
  }
});

router.get("/pools", async (req, res) => {
  try {
    const [flight, weather, price] = await Promise.all([
      bc.getPool(0), bc.getPool(1), bc.getPool(2),
    ]);
    res.json({ success: true, pools: { flight, weather, price } });
  } catch (err) {
    res.status(500).json({ success: false, error: err.message });
  }
});

router.get("/stats", async (req, res) => {
  try {
    const count = await bc.getPolicyCount();
    res.json({ success: true, totalPolicies: count });
  } catch (err) {
    res.status(500).json({ success: false, error: err.message });
  }
});

module.exports = router;
