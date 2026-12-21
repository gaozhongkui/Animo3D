# Livo 3D Privacy Policy

**Effective date:** 2026-08-31

**Last updated:** 2026-12-10

**Contact email:** hhyteam@zhongkuitech.cn

## 1. Overview

Livo 3D is a 3D character animation and augmented reality (AR) app for iPhone and iPad. No Livo 3D
account is required. Recordings, imported media, custom backgrounds and motion analysis are handled
on your device. We do not upload your recordings, selected videos or background photos to operate
these features.

If you enable **Share Usage Analytics** in Settings, the App uses Google Analytics for Firebase to
understand feature usage and technical performance. Analytics is off by default, including for
existing installations that have not made this choice. The App uses Apple StoreKit to manage
purchases, and network services to deliver assets and community models.
These services receive information described below. Local processing of your creative content does
not mean that the App makes no network requests or collects no usage information.

## 2. Creative content and device permissions

### 2.1 Media you choose

You can select videos and photos through Apple's photo picker and import supported audio or model
files through the system file picker. The App receives the items you select; using a picker does
not give the App unrestricted access to your photo library or other files. Selected files may be
copied into the App's private storage so the requested feature can work after you reopen the App.

Custom background photos are processed on your device. The current App does not send these photos
to a cloud photo-to-3D generation service.

### 2.2 Camera and AR

When you choose an AR feature, the App requests camera access. ARKit uses the camera image and
spatial information, such as detected surfaces, to place a 3D model in your surroundings. This
processing takes place on your device. We do not upload AR camera frames or room maps to our
servers. You can revoke camera permission in iOS or iPadOS Settings; AR features will then be
unavailable.

### 2.3 Recordings and audio

Recording captures the App's rendered scene. **In AR mode, a recording may include the real-world
camera background**, including people or objects visible to your camera. Recording does not capture
other apps or your screen outside the rendered scene. The current recorder does not record your
microphone. Background music can be included from a selected audio track.

Finished recordings and generated exports are stored locally. They leave the App when you choose
to share or export them through a destination you select. That destination processes the shared
content under its own terms and privacy policy.

### 2.4 On-device motion analysis

Video Drive uses Google MediaPipe on your device to estimate body-pose landmarks from a video you
select. The selected video and the resulting landmarks are not uploaded for this analysis. The
landmarks drive the character during playback; we do not use them to identify you or build a
biometric identity profile.

## 3. Purchases and subscriptions

Apple processes the monthly auto-renewing subscription and the one-time lifetime purchase through
StoreKit. Apple handles your Apple Account, payment method, billing and refund requests. We do not
receive your card number or payment credentials.

The App reads StoreKit product and transaction information to determine whether you have Pro
access. This includes the purchased product, transaction validity, subscription expiration and,
where provided by Apple, renewal, grace-period or revocation status. The App caches your plan and
expiration locally so it can recognise access between entitlement checks. It checks with StoreKit
when purchases are made or restored and when access is refreshed.

Only if you enable usage analytics, purchase outcomes, product identifiers and whether the App
recognises you as a free or Pro user are included in product analytics. Purchase verification and
restoration work whether analytics is enabled or disabled. Buying Pro does not require analytics
consent and does not change your analytics preference.

## 4. Usage analytics

### 4.1 Your choice comes first

**Usage analytics is off by default.** We do not initialise the Firebase analytics service or queue
usage events before you enable **Settings → Share Usage Analytics**. You can switch it off in the
same place at any time. Turning it off stops future analytics collection and clears the analytics
identifier and analytics data cached by the SDK on this device. It does not send a deletion request
for information previously processed by Google; contact us about applicable deletion rights.

You can use free and Pro features, buy or restore purchases, and create and export work without
enabling analytics. Essential asset downloads, StoreKit requests and community requests still
occur when you use those services; they are separate from optional analytics.

### 4.2 Information sent when enabled

The App records usage events such as screens opened, studio steps, catalogue character/dance/stage
selections, recording and sharing actions, asset-download results and purchase/restore outcomes.
Parameters can include catalogue or product identifiers, elapsed time and success/failure status.
Imported music is identified only as **imported**: the App does not send its filename, path or
user-chosen title. Imported-content identifiers are reduced to an imported-content category.
Photos, videos, audio contents, recordings and pose landmarks are not included in analytics.

Firebase also processes an app-instance identifier and automatically collected technical
information, such as app version, device/operating-system information, language and session
activity. Coarse geographic information may be derived by the analytics service from network
information. The App does not request GPS/location permission. These analytics records may be
associated with the app-instance identifier; they are **not represented as anonymous**.

The App uses the Analytics Core dependency without the advertising-identifier or on-device
advertising conversion modules. Collection of the vendor identifier (IDFV) is disabled, and
advertising storage, advertising user data and personalised advertising consent remain denied,
even when usage analytics is enabled. We do not use analytics to track you across other companies’
apps or websites or display third-party advertisements.

We use enabled analytics to understand feature adoption, identify failed or slow operations,
improve performance across device types and measure purchase flows. Read
[Google's Privacy Policy](https://policies.google.com/privacy) and
[Firebase privacy information](https://firebase.google.com/support/privacy) for information about
Google's processing. Our service-provider arrangements must protect information consistently with
this policy; those services' terms do not remove our responsibilities for information we share.

## 5. Asset delivery and community browsing

Characters, dances, music, stage images and thumbnails may be downloaded from our content storage
hosted on Supabase and its delivery infrastructure. These requests disclose the requested file,
your IP address and standard technical request information to the host. The App caches downloaded
assets locally. Creative media you import is not uploaded to this content host.

Community browsing uses Sketchfab. Search text, selected filters, model requests and standard
network information are sent to Sketchfab to return results. When you open an embedded 3D viewer,
the App loads third-party web content, which may use cookies or other web storage and collect
information under that provider's policy. Downloading a model contacts Sketchfab and/or its file
host. Community models remain subject to their authors' licences.

## 6. Service providers and disclosures

| Service | Purpose | Information involved |
|---|---|---|
| Apple / StoreKit | Payment, entitlement verification, restore and subscription management | Purchase and transaction information; payment credentials stay with Apple |
| Google Analytics for Firebase, only after you opt in | Product usage and performance analysis | Usage events, app-instance identifier, app/device and performance information, purchase outcomes and coarse geographic information |
| Google MediaPipe | Body-pose estimation | Selected video frames and landmarks processed on-device |
| Supabase / asset delivery infrastructure | Content catalogues and downloads | Requested asset, IP address and technical request information |
| Sketchfab / model file hosts | Search, embedded previews and downloads | Search/filter/model requests, network information and web-view data |

We may also receive your email address and the information you choose to include if you contact
support. We use support messages to respond and resolve requests. Information may be disclosed
where required by law or reasonably necessary to protect rights and security. We do not sell your
creative content. Third-party services process information under their applicable terms and
privacy policies; this policy does not replace those policies.

## 7. Storage, retention and deletion

Local recordings, imported files, downloaded models, custom stages, thumbnails and settings remain
in the App's storage until deleted or cleared. Caches may be removed automatically. You can delete
recordings and custom stages using the App's available controls. Deleting the App removes its local
container; **offloading** the App may retain documents and data. Files you exported to Photos,
Files or another service, and device/cloud backups, are separate copies and must be managed in
those locations.

Purchase history is retained by Apple under its policies. Analytics and hosting information are
retained according to the relevant service's retention settings and policies; deleting the App
does not itself request deletion of previously transmitted information. Support correspondence is
kept as needed to resolve the request and satisfy applicable legal requirements. Contact us to
request information about retention or deletion; we will assess the request under applicable law
and the information we can reasonably identify.

## 8. Your choices and rights

You can choose which media to import, whether to enable camera access, whether to use community
web content and where to share exports. Camera permissions can be managed in device Settings. Usage analytics can be enabled or disabled
in **Settings → Share Usage Analytics** inside the App; withdrawing consent does not restrict
free or Pro access.
Subscription cancellation is separate from data deletion: deleting the App does not cancel a
subscription. See the [Terms of Service](https://sites.google.com/view/livo3dtermsofservice) for subscription management.

Depending on your location, you may have rights to access, correct, delete or obtain a copy of
personal information, or to object to or restrict certain processing. Contact
**hhyteam@zhongkuitech.cn** to make a request. We may need information reasonably necessary to verify
and locate the relevant data. We do not maintain a Livo 3D user-account database, and pseudonymous
analytics records cannot always be matched to an email address. Where applicable, you may complain
to your local data-protection authority.

## 9. Security and international processing

The App uses iOS/iPadOS sandboxing for local storage and HTTPS for its network requests. No system
is completely secure. Protect your device and avoid including sensitive information in support
messages or files you share publicly.

Apple, Google, Supabase, Sketchfab and their infrastructure providers may process information in
countries other than your own. Their published privacy and data-processing terms explain their
processing arrangements and relevant safeguards.

## 10. Children's privacy

Livo 3D is not directed to children under 13. We do not knowingly collect personal information
from children under 13. If you believe a child has provided personal information through the App,
contact us so we can investigate and take appropriate action.

## 11. Changes and contact

We may update this policy as the App changes. The date above identifies the latest revision.
Material changes will be communicated where required by applicable law.

Questions or privacy requests: **hhyteam@zhongkuitech.cn**.
