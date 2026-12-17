# Pure protocol boundary

Reserved groups: identity, allocation, surface, transition, preparation, recovery, communication and working_protocol.

Future modules take typed records and requests and return decisions or typed errors. They perform no shell calls, network access, clock reads or filesystem writes. Time and observed state are inputs. Do not add empty modules merely to make the diagram look implemented.
