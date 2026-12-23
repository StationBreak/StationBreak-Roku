# Self-signed certificates (#262)

Fire TV offers to trust a self-signed or private-authority certificate after showing its fingerprint (`feature/onboarding/.../trust/`). Roku cannot offer that step: the `roUrlTransfer` reference lists no call that returns the server's certificate or its fingerprint, or lets the app approve one, so there is nothing to show the viewer or to pin. `SetCertificatesFile` only takes a certificate-authority file the app already has. Turning verification off would accept any certificate, so the channel does not. A server with such a certificate fails to connect; it needs a publicly trusted certificate, or plain http after the cleartext warning.

Checked against https://developer.roku.com/docs/references/brightscript/components/rourltransfer.md and https://developer.roku.com/docs/references/brightscript/interfaces/ifhttpagent.md.
