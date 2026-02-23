import hardhat from "hardhat";
const { ethers } = hardhat;

async function main() {
  const [deployer] = await ethers.getSigners();
  console.log("Deploying with:", deployer.address);

  const RialoShield = await ethers.getContractFactory("RialoShield");
  const contract = await RialoShield.deploy(deployer.address, 500);

  await contract.waitForDeployment();
  console.log("✅ RialoShield deployed to:", await contract.getAddress());
}

main().catch(console.error);
