-- Lets the owner give a vehicle a friendly name (e.g. "Red City Bike").
-- The vehicle code (id) stays the same, so rentals and history are not affected.
ALTER TABLE public.vehicles ADD COLUMN IF NOT EXISTS display_name text;
