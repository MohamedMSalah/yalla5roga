function limit(name: string, maximum: number) {
  const configured = Number(process.env[name]);
  return Number.isInteger(configured) && configured > 0 ? Math.min(configured, maximum) : maximum;
}

export const meetupDiscoveryLimit = limit("SMART_MEETUP_MAX_RESULTS", 50);
export const meetupRecommendationLimit = limit("SMART_MEETUP_BATCH_SIZE", 10);
