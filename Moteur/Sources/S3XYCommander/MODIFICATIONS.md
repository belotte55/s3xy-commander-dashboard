Modified copy of https://github.com/niklaswa/S3XYCommander (MIT license, see LICENSE),
revision 2d8e7555e29efc18db9a5d67aa1dd8f64b9c04be.

- **Read-only**: `Actions.swift`, `tryAction` and `sendRawCommand` were removed. The only messages
  sent to the Commander are the key exchange, the phone's identification and the subscriptions.
- Scanning stops as soon as the known Commander is seen.
- `disconnect()` releases any pending wait, which makes timeouts possible.
- The data stream is registered immediately, so no disconnection is missed.
- No repeated system alert while Bluetooth is off.
