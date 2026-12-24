# Universal Grocery ERP

A unified, cross-platform Grocery ERP system built with **Flutter / Dart** (Windows, Android, iOS, Web, Tablets), **NestJS / TypeScript**, **PostgreSQL / Prisma**, and **Docker**.

## Architecture & Technical Documentation

- [01 - System Architecture, Module Dependencies & Offline Sync](docs/01-system-architecture.md)
- [02 - Database ER Diagram & Complete Prisma Schema](docs/02-database-schema.md)
- [03 - REST API Endpoint Specification](docs/03-api-specification.md)
- [04 - Flutter Folder Architecture & Cross-Platform Design](docs/04-flutter-architecture.md)
- [05 - Cross-Platform Testing Strategy & Milestones](docs/05-testing-and-milestones.md)

---

## Quickstart (Docker Compose)

1. Copy environment variables:
   ```sh
   cp .env.example .env
   ```
2. Start PostgreSQL, NestJS Backend, and Nginx:
   ```sh
   docker compose -f docker/docker-compose.yml up -d --build
   ```
3. Run Prisma migrations and seed initial data:
   ```sh
   cd apps/backend
   npx prisma migrate deploy
   npm run prisma:seed
   ```
4. Default SuperAdmin credentials (seeded):
   - **Username**: `admin`
   - **Password**: `Admin@123`
   - **Quick POS PIN**: `1234`
5. Verify endpoints:
   - **Health Check**: `http://localhost:3000/api/v1/health`
   - **Swagger / OpenAPI Docs**: `http://localhost:3000/api/docs`

---

## Backend Development & Tests

```sh
cd apps/backend
npm install
npx prisma generate
npm run build
npm test
```

---

## Flutter Cross-Platform Setup & Release Builds

```sh
cd apps/flutter_app
flutter pub get
dart run build_runner build --delete-conflicting-outputs
flutter analyze
flutter test
```

Build targets:
- **Windows Desktop**: `flutter build windows --release`
- **Android APK / AAB**: `flutter build apk --release` and `flutter build appbundle --release`
- **iOS**: `flutter build ios --release --no-codesign` (on macOS)
- **Web**: `flutter build web --release`

---

## Database Backup & Restoration

Run inside the `grocery_erp_postgres` container:

- **Create compressed backup**:
  ```sh
  docker exec grocery_erp_postgres sh /scripts/backup.sh
  ```
- **Restore from backup**:
  ```sh
  docker exec grocery_erp_postgres sh /scripts/restore.sh /backups/<backup_file>.sql.gz
  ```

Cross-platform CI/CD builds and tests are automated in [.github/workflows/ci-cd.yml](.github/workflows/ci-cd.yml).
