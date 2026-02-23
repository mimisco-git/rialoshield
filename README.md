# 🛡️ RialoShield
**Parametric Insurance — Powered by Rialo**

> Real-world events. Onchain triggers. Automatic payouts.
> No claims. No middlemen. No paperwork. Ever.

---

## 🧠 What Is Parametric Insurance?

Traditional insurance: *event happens → file claim → wait → maybe get paid*

Parametric insurance: *event happens → contract reads data → you get paid instantly*

RialoShield is parametric insurance powered by Rialo's ability to read real-world APIs natively onchain — no oracles, no bridges, no middleware.

---

## 📦 Coverage Products

| Product | Trigger | Payout |
|---------|---------|--------|
| **Flight Delay** | Flight delayed ≥ X minutes | 5× premium |
| **Crop / Rainfall** | Rainfall < X mm in 7 days | 8× premium |
| **Price Drop** | Crypto drops ≥ X% in 24h | 3× premium |

---

## 🏗️ Architecture

```
User (Browser)
    │
    ├── index.html ─── Beautiful web dashboard (buy policies, view status)
    │
    └── src/server.js ─── Express API
            │
            ├── src/oracle.js ─── Watches real-world data, triggers payouts
            │       ├── AviationStack API (flight delays)
            │       ├── OpenWeatherMap API (rainfall)
            │       └── CoinGecko API (price drops)
            │
            ├── src/blockchain.js ─── Rialo contract calls
            │
            └── contracts/RialoShield.sol ─── The insurance contract
```

---

## 🚀 Quick Start

### 1. Install
```bash
npm install
```

### 2. Configure
```bash
cp .env.example .env
# Fill in API keys and contract address
```

### 3. Deploy Contract
```
- Open Remix IDE (remix.ethereum.org)
- Paste contracts/RialoShield.sol
- Deploy to Rialo testnet with:
    _oracle: your oracle wallet address
    _feeBps: 500 (= 5% platform fee)
- Copy deployed address to .env → CONTRACT_ADDRESS
```

### 4. Run
```bash
npm start
# Open http://localhost:3000
```

---

## 🌍 Why This Matters for Nigeria / Africa

- **Crop insurance** — Nigerian farmers have virtually no access to affordable agricultural insurance. Parametric models based on rainfall data can serve them directly, with zero paperwork.
- **Crypto holders** — Protect against sudden market crashes without selling.
- **Travelers** — Flight delay cover that actually pays, automatically.

---

## 🔮 Why Only Rialo Can Do This

Rialo reads real-world APIs **natively onchain** — no oracles, no Chainlink, no off-chain middleware. Other chains can't do this. This is the specific Rialo superpower RialoShield is built for.

---

## 📋 Rialo Builderthon Pitch

> RialoShield is parametric insurance that works.
> No claims. No adjusters. No waiting.
> Real-world events are read directly onchain by Rialo.
> When your trigger fires — your payout lands automatically.
> 
> We're starting with flight delays, crop rainfall, and crypto price drops —
> but this is just the beginning of a new insurance primitive
> that only Rialo makes possible.

---

## 🛣️ Roadmap

- [x] Smart contract (3 coverage types)
- [x] Oracle engine (real-world data → payout trigger)
- [x] Web dashboard (buy, preview, track policies)
- [x] REST API
- [ ] Connect wallet + live contract calls in frontend
- [ ] More coverage types (hospital admission, earthquake, drought)
- [ ] DAO governance for pool management
- [ ] Mobile-friendly interface
- [ ] Stablecoin (USDC) premiums & payouts

---

Built with ❤️ for the Rialo Builderthon
