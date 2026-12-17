# Client boundary

Reserved for reading accepted state, invoking pure decisions and arranging Git/filesystem effects. CLI parsing lives in bin; policy decisions do not. Retry only identifiable operations and surface unknown outcomes honestly. No coordination daemon is required.
