import { dataSummary, GameDataError, loadGameData, resolveDataDir } from "../data/loader.js";

try {
  const dataDir = resolveDataDir();
  const data = loadGameData(dataDir);
  const summary = dataSummary(data);
  console.log(`Game data is valid. Source: ${dataDir}`);
  for (const [key, value] of Object.entries(summary)) {
    console.log(`  ${key}: ${Number.isInteger(value) ? value : value.toFixed(2)}`);
  }
} catch (error) {
  if (error instanceof GameDataError) {
    console.error(error.message);
  } else {
    console.error(error);
  }
  process.exitCode = 1;
}
