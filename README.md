# Café POS

[Download the Windows demo](https://github.com/Mohamed-Elrefaey/caffe-resturant-cachir/releases/download/v1.0-demo/CafePOS-windows-demo.zip). It is a debug-signed sideload build with no printer support, and it needs no GitHub account.

Offline point of sale for cafés and restaurants, built with Flutter for Windows. Everything runs on the machine: no internet, no server, all data in a local SQLite database.

![logo](assets/branding/logo.png)

## What it does

- Point of sale with categories, products and modifiers, takeaway and dine-in
- Floor plan with areas and tables, table status and transfers
- Kitchen screen for incoming orders
- Reservations, customers, employees and expenses
- Reports over sales, products and shifts
- Menu management (sections, tables, categories, products)
- Thermal receipt printing through the Windows printer driver
- Settings with SQLite backup and restore

## Roles

| Screen | Admin | Branch manager | Cashier | Waiter |
|---|:---:|:---:|:---:|:---:|
| POS / takeaway | yes | yes | yes | no |
| Tables | yes | yes | yes | yes |
| Orders | yes | yes | yes | yes (no payment) |
| Reservations | yes | yes | yes | yes |
| Kitchen screen | yes | yes | yes | yes |
| Payment and printing | yes | yes | yes | no |
| Reports | yes | yes | no | no |
| Expenses | yes | yes | no | no |
| Menu management | yes | no | no | no |
| Employees | yes | no | no | no |
| Settings and backup | yes | no | no | no |

## Keyboard shortcuts

| Key | Action |
|---|---|
| `F1` | New order / POS |
| `F2` | Tables |
| `F3` | Orders |
| `F4` | Reports |
| `Esc` | Close dialogs |
| `Ctrl + P` | Print the current receipt |

## Tech stack

| Layer | Technology |
|---|---|
| UI | Flutter (Windows desktop), Material, Arabic and English with RTL |
| State | Riverpod |
| Database | SQLite through Drift, with generated DAOs |
| Navigation | go_router with role guards |
| Printing | pdf + printing |
| Architecture | core / features / routing |

## Project structure

```
lib/
  core/        database, DAOs, theme, settings, keyboard navigation, money helpers
  features/    one folder per feature (auth, pos, tables, orders, kitchen, reports, ...)
  routing/     go_router routes and role guards
installer/     Inno Setup script and user manual (the built setup file is not tracked)
test/          widget and data tests
```

## Run it

```bash
flutter pub get
dart run build_runner build --delete-conflicting-outputs
flutter run -d windows
```

Keep the project folder path free of `&` and other special characters. CMake on Windows fails on those paths.

## Build for distribution

```bash
flutter build windows --release
```

Copy the whole `build\windows\x64\runner\Release` folder, not only the exe, because the app needs the DLLs next to it.

An Inno Setup script is in `installer/cafe_pos_installer.iss`. It builds `CaffeResturant-Setup.exe` into `installer/output/` (not tracked in git), next to the user manual PDF.

## Default sign in

| Role | PIN |
|---|---|
| Admin | `0000` |
| Cashier | `1234` |
| Waiter | `5678` |

First launch seeds two sections, eight tables, three categories, twelve products and the three users above.

## Backup

Settings (admin only) saves a copy of the SQLite file wherever you choose and restores a previous copy. A restore needs an app restart.

## Author

Built by [Mohamed Elrefaey](https://github.com/Mohamed-Elrefaey), Flutter developer.
[LinkedIn](https://www.linkedin.com/in/mohamed-elrefaey-flutter/) · [Portfolio](https://mohamedelrefaey.surge.sh)
