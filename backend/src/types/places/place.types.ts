import type {
  place_budgets_budget_level,
  place_prices_pricing_unit,
  weekday,
} from "@prisma/client";

export type Place = { id: string; name: string } & Record<string, unknown>;
export type OutingVibe = "food" | "activity" | "outdoor" | "movie";
export type PriceLevel = place_budgets_budget_level;
export type Weekday = weekday;
export type PlaceHour = {
  id: string; place_id: string; day: Weekday; opens_at: Date | null; closes_at: Date | null;
  is_closed: boolean; closes_next_day: boolean;
};
export type PlaceImage = {
  id: string; place_id: string; image_url: string; caption: string | null; sort_order: number;
  publication_status: "draft" | "published" | "archived"; identity_status: "pending" | "verified" | "rejected";
  credit: { provider: string; source_url: string; license: string | null; license_url: string | null; attribution: string | null } | null;
};
export type PlacePrice = {
  id: string; place_id: string; label: string; amount: string; currency: string; pricing_unit: place_prices_pricing_unit;
};
export type PlaceImageRights = { license: string; source_url: string; attribution: string };

export type CreatePlaceInput = {
  brand_id?: string | null;
  branch_name?: string | null;
  brand?: { name: string; aliases: string[]; identity?: string };
  source?: string;
  source_type?: string;
  source_id?: string;
  category_id?: string;
  area_id?: string;
  vibes?: string[];
  name_ar?: string;
  name_en?: string;
  address?: string;
  city?: string;
  district?: string;
  phone?: string;
  website?: string;
  opening_hours?: string;
  status?:
    | "active"
    | "temporarily_closed"
    | "permanently_closed"
    | "unverified";
  name: string;
  area?: string;
  vibe?: OutingVibe;
  description?: string;
  cover_image_url?: string;
  cover_image_rights?: PlaceImageRights;
  price_level?: PriceLevel;
  price_min?: number | null;
  price_max?: number | null;
  currency?: string;
  latitude?: number | null;
  longitude?: number | null;
  featured?: boolean;
};

export type UpdatePlaceInput = Partial<CreatePlaceInput>;

export type FindNearbyPlacesInput = {
  lat: number;
  lng: number;
  radiusKm?: number;
  vibe?: OutingVibe;
  limit?: number;
  offset?: number;
};

/** Row returned by the raw nearby query. Decimals arrive as strings. */
export type NearbyPlace = Place & { latitude: number; longitude: number; distance_km: number };

export type UpsertPlaceHourInput = {
  place_id: string;
  day: Weekday;
  opens_at?: Date | null;
  closes_at?: Date | null;
  is_closed?: boolean;
  closes_next_day?: boolean;
};

export type CreatePlaceImageInput = {
  place_id: string;
  image_url: string;
  caption?: string | null;
  sort_order?: number;
  rights?: PlaceImageRights;
};

export type CreatePlacePriceInput = {
  place_id: string;
  label: string;
  amount: number;
  currency?: string;
  pricing_unit?: place_prices_pricing_unit;
};
