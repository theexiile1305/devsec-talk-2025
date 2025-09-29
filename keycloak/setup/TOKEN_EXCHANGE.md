# Token Exchange (Keycloak 26.2+)

1. Open **Clients → payments → Tokens & Claims → Token Exchange**.
2. Enable **Standard Token Exchange**.
3. Add **Permitted clients** → select `orders`.
4. Save.

Then `orders` can call the token endpoint with:
```
grant_type=urn:ietf:params:oauth:grant-type:token-exchange
subject_token=<USER_ACCESS_TOKEN>
requested_token_type=urn:ietf:params:oauth:token-type:access_token
audience=payments
client_id=orders
client_secret=<orders-secret>
```
