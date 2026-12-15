# Mobileraker - A free mobile app for klipper

[![GitHub Tag](https://img.shields.io/github/v/tag/clon1998/mobileraker?filter=android*&style=for-the-badge&logo=android&label=Version&color=%2334A853)](https://play.google.com/store/apps/details?id=com.mobileraker.android)
[![GitHub Tag](https://img.shields.io/github/v/tag/clon1998/mobileraker?filter=ios*&style=for-the-badge&logo=apple&label=Version&color=%23000000)](https://apps.apple.com/us/app/mobileraker/id1581451248)

![GitHub issues](https://img.shields.io/github/issues/Clon1998/mobileraker?style=for-the-badge)
![GitHub Repo stars](https://img.shields.io/github/stars/Clon1998/mobileraker?style=for-the-badge)
![GitHub all releases](https://img.shields.io/github/downloads/clon1998/mobileraker/total?style=for-the-badge)

[![Crowdin](https://badges.crowdin.net/mobileraker-app/localized.svg)](https://crowdin.com/project/mobileraker-app)

[//]: # (![Custom badge]&#40;https://img.shields.io/endpoint?color=%235fd102&style=for-the-badge&url=https%3A%2F%2Fplayshields.herokuapp.com%2Fplay%3Fi%3Dcom.mobileraker.android%26l%3DAndroid%26m%3D%24installs&#41;)

---

## Table of Content

1. [Download the app](#get-mobileraker-now)
2. [General](#general)
3. [Push-Notifications](#push-notifications--remote-notification)
4. [App Screenshots](#app-impressions)
5. [Translations](#translations)
6. [Environment Setup for Contribution](#environment-setup-for-contribution)
7. [Changelog](#changelog)
8. [License](#license)

---

## Get Mobileraker now!

[!["PlayStore"](https://img.shields.io/badge/Google_Play-414141?style=for-the-badge&logo=google-play&logoColor=white)](https://play.google.com/store/apps/details?id=com.mobileraker.android)
[!["AppStore"](https://img.shields.io/badge/App_Store-0D96F6?style=for-the-badge&logo=app-store&logoColor=white)](https://apps.apple.com/us/app/mobileraker/id1581451248)
[!["GitHub"](https://img.shields.io/badge/GitHub-4078c0?style=for-the-badge&logo=github&logoColor=white)](https://github.com/Clon1998/mobileraker/releases/latest)

---

## General

🏷️ Mobileraker works as a simple UI for Klipper on the phone. Connect it to an existing moonraker installation and
control the printer.

🧰 With Mobileraker, the user has access to critical machine commands:

- Pause, Resume, Stop a print job
- Monitor the print progress
- Control all axis of the machine
- Control the heaters
- Get the current temperature readings
- Control fans
- Control pins like LEDs
- Send GCode Macros
- Emergency Stop the machine

🛠️ Additionally, Mobileraker enables the user to monitor the machine via an integrated webcam viewer with support for
multiple cams, interact with the machine through the GCode console and browse the available GCode files to start a new
print job.
Mobileraker also offers comfort features like remote push notifications about the progress of a print job, temperature
presets.

✨ One more thing ...
Mobileraker can manage multiple machines!

✍🏻 Some final words from the project owner:
Hi,
My name is Patrick Schmidt, and I am the developer of Mobileraker. Mobileraker started as a small side project with the
intention to be able to control My 3D printer via My phone. After posting some screenshots of the app to the 3D printing
community, the public interest in Mobileraker grew, and I published it to the app stores.
As I am only able to work on Mobileraker in my free time, I am always thankful for support and feedback. Either via
lovely messages of people enjoying Mobileraker, good reviews in the store or through donations. I hope you enjoy
Mobileraker and happy printing 🙏!

## Push Notifications / Remote Notification

> **Note**  
> Android's progress notification (Shown in the Impression Images) is not supported anymore, due to a change in a 3rd
> party [library](https://pub.dev/packages/awesome_notifications). As soon as this library offers support for this kind
> of
> notification again, I will revisit the implementation (Feel free to contribute).

Mobileraker allows users to enable push notifications, which are also delivered if your phone is not in the same network
as your klipperized 3D printer. To allow Mobileraker to send push notifications to your phone, please install and
configure the [Mobileraker's Companion](https://github.com/Clon1998/mobileraker_companion). You can learn more about it
by visiting the [Mobileraker's Companion](https://github.com/Clon1998/mobileraker_companion) GitHub project to learn
more.

## App Impressions

<img src="misc/AppMockUp&#32;Screenshots/Google&#32;Pixel&#32;4&#32;XL&#32;(1520x3040)/Google Pixel 4 XL Screenshot 0.png" width="23%"></img> <img src="misc/AppMockUp&#32;Screenshots/Google&#32;Pixel&#32;4&#32;XL&#32;(1520x3040)/Google Pixel 4 XL Screenshot 1.png" width="23%"></img> <img src="misc/AppMockUp&#32;Screenshots/Google&#32;Pixel&#32;4&#32;XL&#32;(1520x3040)/Google Pixel 4 XL Screenshot 2.png" width="23%"></img> <img src="misc/AppMockUp&#32;Screenshots/Google&#32;Pixel&#32;4&#32;XL&#32;(1520x3040)/Google Pixel 4 XL Screenshot 3.png" width="23%"></img>
<img src="misc/AppMockUp&#32;Screenshots/Google&#32;Pixel&#32;4&#32;XL&#32;(1520x3040)/Google Pixel 4 XL Screenshot 4.png" width="23%"></img> <img src="misc/AppMockUp&#32;Screenshots/Google&#32;Pixel&#32;4&#32;XL&#32;(1520x3040)/Google Pixel 4 XL Screenshot 5.png" width="23%"></img> <img src="misc/AppMockUp&#32;Screenshots/Google&#32;Pixel&#32;4&#32;XL&#32;(1520x3040)/Google Pixel 4 XL Screenshot 6.png" width="23%"></img> <img src="misc/AppMockUp&#32;Screenshots/Google&#32;Pixel&#32;4&#32;XL&#32;(1520x3040)/Google Pixel 4 XL Screenshot 7.png" width="23%"></img>

## Translations

Mobileraker already supports multiple languages, but it relies on contributions to add new languages and keep existing
translations up to date. If you want to add your own language or update an existing one, please feel free to open a Pull
Request (PR). This [guide](docs/contribute_i18n.md) provides details on the structure of translation keys and how to add
a new language.

## Environment Setup for Contribution

> **Note:**   
> This section outlines the steps required for contributors who wish to enhance or contribute to the project, or for
> those who want to build the app locally.

1. **Flutter and FlutterFire Installation:**
   - Ensure that you have [Flutter](https://docs.flutter.dev/get-started/install "Flutter installation instructions")
     and [FlutterFire](https://firebase.google.com/docs/flutter/setup?platform=android#install-cli-tools "Firebase Flutter Command Line tools installation instructions")
     installed on your machine.

2. **Import Project into IDE:**
   - Import the project into your preferred Integrated Development Environment (IDE).

3. **Clone the `mobileraker_pro_pub` Repository:**
   - The supporter features are closed source. [mobileraker_pro_pub](https://github.com/Clon1998/mobileraker_pro_pub) is
     a public stub with the same API, so you can build the app without them. Its README lists what is missing.
   - Clone it into the same location as the `mobileraker` repository:
     ```bash
     .
     ├── mobileraker
     └── mobileraker_pro_pub
     ```

4. **Use the Stub:**
   - Create a `pubspec_overrides.yaml` in the `mobileraker` folder. This way you don't have to change `pubspec.yaml`:
     ```yaml
     dependency_overrides:
       mobileraker_pro:
         path: ../mobileraker_pro_pub
     ```
   - Don't commit this file.

5. **Generate Required Files:**
   - Run the following commands in the `mobileraker` folder, in this order:
     ```bash
     (cd common && flutter pub get && dart run build_runner build)
     (cd ../mobileraker_pro_pub && flutter pub get && dart run build_runner build)
     flutter pub get && dart run build_runner build
     ```

6. **Firebase Configuration:**
   - The app needs a Firebase project to start. Run the following command in the `mobileraker` folder to set up your own
     for Android and iOS:
     ```bash
     flutterfire configure
     ```
   - Replace `lib/firebase_options.dart` in the `mobileraker_pro_pub` repository with the generated
     `firebase_options.dart`. Don't commit it.

7. **Run the App:**
   - Run the app on your preferred device or emulator. Happy coding!
   - Debug builds unlock all supporter features. The closed source ones show a placeholder or stay empty.
   - Release builds need your own signing config, on iOS also your own team and bundle IDs.

---

## Changelog

The changelog can be found in [docs/changelog.md](docs/changelog.md).

## License

The project is licensed under the Mobileraker License v2, an updated version of the Mobileraker License v1 crafted by
Patrick Schmidt which itself was based on the MIT license.
This license permits non-commercial use, redistribution, and modification of the software and documentation, provided
that copyright and permission notices are preserved. However, commercial usage is restricted unless explicit written
consent is obtained from Patrick Schmidt, who also maintains all intellectual property rights.

The project was initially licensed under the MIT License until the 11th of June 2023. Afterward, it transitioned to the
Mobileraker License v1 until the 19th of May 2024. Since then, the project is licensed under the Mobileraker License v2.

For more details, please refer to the [LICENSE](LICENSE) file.

## Repobeats

![Alt](https://repobeats.axiom.co/api/embed/4b14f21342f3066389fba0d6e2ebf469f1033848.svg "Repobeats analytics image")
