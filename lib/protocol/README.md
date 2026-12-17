# Pure protocol boundary

Domain owns typed v0 records and policy. Codec is their single JSON boundary. Transition makes pure decisions and typed failures; it performs no Git, clock or filesystem IO. See `protocol/v0.md` for the implemented contract. V1 types are added only with their first real behavior.
