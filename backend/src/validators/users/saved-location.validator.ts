import { z } from "zod";
import { nullableTransportationMode } from "./transportation.validator.js";
import {
  savedLocationPrivacyModes,
  savedLocationTypes,
  startingLocationSources,
} from "../../types/users/saved-location.types.js";

const uuid = z.uuid().transform(id => id.toLowerCase());
export const savedLocationIdParamsSchema = z.object({ id: uuid });
export const currentUserLocationIdParamsSchema = z.object({ locationId: uuid });
export const currentUserDefaultLocationSchema = z.strictObject({ locationId: uuid });
const savedLocationFields = z.strictObject({
  name: z.string().trim().min(1).max(100),
  location_type: z.enum(savedLocationTypes),
  latitude: z.number().min(-90).max(90),
  longitude: z.number().min(-180).max(180),
  approximate_area: z.string().trim().min(1).max(100).nullable().optional(),
  address: z.string().trim().min(1).max(1000).nullable().optional(),
  place_id: z.guid().nullable().optional(),
  preferred_transportation_mode: nullableTransportationMode.optional(),
  privacy_mode: z.enum(savedLocationPrivacyModes).optional(),
  group_permissions: z
    .array(
      z.strictObject({
        group_id: z.uuid(),
        privacy_mode: z.enum(savedLocationPrivacyModes),
      }),
    )
    .max(100)
    .optional(),
  set_as_default: z.boolean().optional(),
});
const createFields = savedLocationFields.extend({ client_id: uuid.optional(), first_location_only: z.boolean().optional() });
const editFields = savedLocationFields.partial().extend({
  client_edit_id: uuid.optional(),
  base_updated_at: z.iso.datetime().optional(),
});
export const savedLocationBodySchema = createFields;
export const updateSavedLocationBodySchema = editFields
  .refine((value) => Object.keys(value).length > 0, "Provide at least one field")
  .refine(
    ({ client_edit_id, base_updated_at }) => (client_edit_id === undefined) === (base_updated_at === undefined),
    "Provide the client edit ID and base timestamp together",
  )
  .refine(
    ({ latitude, longitude }) => (latitude === undefined) === (longitude === undefined),
    "Provide latitude and longitude together",
  );
export const startingLocationSelectionSchema = z.strictObject({
  source: z.enum(startingLocationSources),
  referenceId: uuid,
});

export const savedLocationTypeAliases = {
  HOME: "home", WORK: "work", UNIVERSITY: "university", GYM: "gym",
  PARENTS_HOUSE: "parents_house", CUSTOM: "custom",
} as const;
const typeAliases = savedLocationTypeAliases;
const aliases = {
  type: z.enum(Object.keys(typeAliases) as (keyof typeof typeAliases)[]).optional(),
  setAsDefault: z.boolean().optional(),
};

function normalizeLocationAliases<T extends { type?: keyof typeof typeAliases; location_type?: typeof savedLocationTypes[number];
  set_as_default?: boolean; setAsDefault?: boolean }>({ type, setAsDefault, ...rest }: T) {
  return {
    ...rest,
    ...(type !== undefined && { location_type: typeAliases[type] }),
    ...(setAsDefault !== undefined && { set_as_default: setAsDefault }),
  };
}
function consistentAliases(data: { type?: keyof typeof typeAliases; location_type?: typeof savedLocationTypes[number];
  set_as_default?: boolean; setAsDefault?: boolean }) {
  return (!data.type || !data.location_type || typeAliases[data.type] === data.location_type) &&
    (data.setAsDefault === undefined || data.set_as_default === undefined || data.setAsDefault === data.set_as_default);
}
export const currentUserCreateLocationSchema = createFields.partial({ location_type: true }).extend(aliases)
  .refine(consistentAliases, "Provide consistent location fields")
  .transform(data => savedLocationBodySchema.parse(normalizeLocationAliases(data)));
export const currentUserUpdateLocationSchema = editFields.extend(aliases)
  .refine(consistentAliases, "Provide consistent location fields")
  .transform(normalizeLocationAliases)
  .pipe(updateSavedLocationBodySchema);
