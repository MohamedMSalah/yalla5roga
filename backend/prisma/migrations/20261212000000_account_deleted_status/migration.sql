-- Commit separately so the following migration can use the new enum value.
ALTER TYPE users_status ADD VALUE 'deleted';
