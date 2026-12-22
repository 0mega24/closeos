-- Role: the rack demo network. Every machine signs its packets with this key (needs a data card),
-- so the remote service obeys commands. Use your own secret, not this one.
return { etc = { msg = { key = "demo-secret-change-me" } } }
