export function getHealth() {
  // Liveness intentionally does not depend on database or storage availability.
  return { status: 'ok', service: 'AssetCare API' };
}
