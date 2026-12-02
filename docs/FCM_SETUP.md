# WINNA Firebase Cloud Messaging setup

WINNA uses Firebase Cloud Messaging (FCM) for remote Android push notifications. Firebase client identifiers are supplied at build time; no Firebase service-account private key belongs in the mobile app or Git repository.

## Firebase Android app

1. Create or select the Firebase project managed by the WINNA project administrator.
2. Add an Android app with package name `com.winnagroup.winna`.
3. Enable Firebase Cloud Messaging for the project.
4. From the Firebase project settings, copy the Android app's `apiKey`, `appId`, `messagingSenderId`, `projectId`, and (if present) `storageBucket`.
5. In GitHub repository Settings > Secrets and variables > Actions > Variables, add these repository variables:
   - `WINNA_FIREBASE_API_KEY`
   - `WINNA_FIREBASE_APP_ID`
   - `WINNA_FIREBASE_SENDER_ID`
   - `WINNA_FIREBASE_PROJECT_ID`
   - `WINNA_FIREBASE_STORAGE_BUCKET` (optional)
6. Re-run the Android workflow. The mobile app only initializes Firebase when the required identifiers are present. These Firebase client identifiers are not service-account credentials.

## API sender credentials

The API uses Firebase Admin SDK with Application Default Credentials. On the API host, the project administrator must enable the Firebase Cloud Messaging API and configure:

- `FIREBASE_PROJECT_ID`: the Firebase project ID.
- `GOOGLE_APPLICATION_CREDENTIALS`: path to a service-account JSON file mounted securely on the API host, with permission to send FCM messages.

Never commit the service-account JSON or paste its private key into source code, chat, or build logs. Keep it outside the repository and restrict file access to the API process.

## What the integration does

- Authenticated devices register their FCM token at `POST /api/v1/notifications/devices`.
- The API stores each token against the authenticated user and removes invalid tokens after delivery failures.
- New persisted WINNA notifications are sent to that user's registered devices.
- Notification taps route to the content detail page when the payload identifies a content item; other notifications open the in-app notification centre.
- Foreground events update the unread badge and show an in-app alert.

## Verification checklist

1. Install a build made with the Firebase client variables configured.
2. Sign in and allow notifications when Android asks.
3. Confirm the device token is stored through the authenticated API.
4. With the app in the background, trigger a notification for that account and confirm Android displays it.
5. Tap it and confirm WINNA opens the relevant in-app destination.
6. Repeat with the app foregrounded and with it fully closed.

Push delivery is not active until the Firebase project and API service-account environment are configured on the respective systems.
