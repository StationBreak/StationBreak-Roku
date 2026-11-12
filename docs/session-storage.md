# Session storage

The signed-in session is kept in the channel's **registry** (`roRegistrySection`, section `stationbreak.session`), which is
the platform's per-channel storage on a Roku. There is no other store used on this device, and this app adds no encryption of its
own on top of it: the token is as safe as the platform's registry is. The registry is private to the channel, is not readable by
other channels, and is removed with the channel.

Code: `src/source/platform/SessionStore.bs` (the registry calls, through an object it is given) and `src/source/jellyfin/JfSession.bs`
(what a session is and what is trusted on reading it back).

## Exactly what is stored

All values are text. One session is these nine keys (`JfSessionKeys()`):

| key           | value                                                                                  |
| ------------- | -------------------------------------------------------------------------------------- |
| `v`           | the stored format, `1`; any other value reads as no session                            |
| `scheme`      | `http` or `https`                                                                      |
| `host`        | the server's host as the address parser read it                                        |
| `port`        | the port, digits                                                                       |
| `subpath`     | the server's base path, empty or `/a/b`                                                |
| `viaFallback` | `1` when the app chose http after https failed, else `0`                               |
| `ack`         | `1` when the user confirmed the unencrypted connection to exactly this address, else `0` |
| `userId`      | the signed-in user's id (32 lower-case hex)                                            |
| `token`       | **the access token**, a secret                                                         |

Outside the session, under its own key:

| key        | value                                                                                              |
| ---------- | -------------------------------------------------------------------------------------------------- |
| `deviceId` | an install id (32 lower-case hex), made once from the platform's random UUID and kept for good |

Never stored: the password, the user name, the Quick Connect secret, any server text, any URL with a query.

## Behaviour

- **Read** (`SessionStoreRead`): every value is re-checked as a whole (the address through `JfServerAddress`, the id, the token
  length, the format). A store that fails any check, or lacks any key, is no session: the app asks for sign-in.
- **Write** (`SessionStoreWrite`): the session is checked first, then every key is written and the section flushed. If any step fails,
  every key of the session is deleted again, so a half-written session is never left to be read.
- **Clear** (`SessionStoreClear`, sign-out): deletes the nine keys and flushes. The device id stays, so a new sign-in is the same device
  to the server.
- **Device id** (`SessionStoreDeviceId`): the one kept, else a new one made and flushed. If it cannot be kept, none is used (a device id
  that changes on every launch would fill the server's device list).

## Sign-out

On the live screen, Rewind (the remote's `<<`) asks "Sign out of this server?". Confirming clears the registry at once, asks the server
to revoke the token without waiting for the answer (`POST Sessions/Logout`, best effort), stops the picture and starts the sign-in again.
The key is this port's own choice (there is no settings screen yet; the reference does not specify one for this device).

## In memory

While signed in the session is held inside `SignInScene` and is not an interface field (any component can read a field). The rest of the
app gets `m.global.session = { baseUrl, token, deviceId }`, set on sign-in and to `{}` on sign-out. A clear that fails at sign-out
(`SessionStoreClear` returns false) shows a fixed error, never "signed out", and is tried again before the next sign-in.
