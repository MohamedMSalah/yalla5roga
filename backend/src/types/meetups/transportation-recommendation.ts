export const meetupRoadModes = ["CAR", "TAXI", "WALKING", "BICYCLE", "MOTORCYCLE", "MOTOR_SCOOTER"] as const;
export const meetupTransitModes = ["METRO", "PUBLIC_TRANSPORTATION"] as const;
export const meetupTransportationModes = [...meetupRoadModes, ...meetupTransitModes] as const;
export const transportationAvailability = ["AVAILABLE", "NO_ROUTE", "UNSUPPORTED", "TEMPORARILY_UNAVAILABLE",
  "STARTING_LOCATION_REQUIRED", "CONSENT_REQUIRED"] as const;

export type MeetupTransitMode = typeof meetupTransitModes[number];
export type MeetupTransportationMode = typeof meetupTransportationModes[number];
export type TransportationAvailability = typeof transportationAvailability[number];
export type TransportationOption = {
  mode: MeetupTransportationMode;
} & ({
  availability: "AVAILABLE";
  isAvailable: true;
  durationSeconds: number;
  distanceMeters: number;
  isBest: boolean;
} | {
  availability: Exclude<TransportationAvailability, "AVAILABLE">;
  isAvailable: false;
  durationSeconds: null;
  distanceMeters: null;
  isBest: false;
});
