# seller_hub — KrishiDukaan Admin Panel

Flutter web admin panel for the EBS team. Despite the folder name, this is the **admin** app, not the seller app.

It manages products and variants, categories, collections, brands, technical names, hero banners, orders (including creating orders for customers and Shiprocket shipments), users, staff access and sales agents, sellers and their KYC documents, merchandising, and marketing/attribution. It talks to the backend's `/api/v1/admin/*` routes and signs in with an admin email OTP or password.

## Configuration

| `--dart-define` | Purpose | Default |
|---|---|---|
| `API_BASE_URL` | Backend API base URL | Production Cloud Run API |
| `WS_BASE_URL` | Realtime WebSocket URL | Derived from the API URL |

The default points at **production**. For local work against a local backend, pass `--dart-define=API_BASE_URL=http://localhost:8080`.

## Development

```bash
flutter pub get
flutter run -d chrome --dart-define=API_BASE_URL=http://localhost:8080
```

## Production build and deploy

```bash
flutter build web --release
docker build -t seller-hub .
```

The Docker image is nginx serving the prebuilt `build/web` folder (`nginx.conf`), listening on `$PORT` (8080) for Cloud Run. Run `flutter build web` before `docker build`; the image does not build Flutter itself.

## Related apps

- `ebs_biocrop_backend` — Spring Boot API used by all three web apps
- `seller_website` — customer storefront (ebskrishidukaan.com)
- `seller_portal` — seller panel
