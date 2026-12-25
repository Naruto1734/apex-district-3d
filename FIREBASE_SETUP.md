# Firebase cloud sync setup

The game now includes Firebase Authentication and Cloud Firestore sync code.
It is disabled until you add a Firebase config file.

## 1. Create a Firebase project

1. Go to https://console.firebase.google.com/
2. Create a project.
3. Add a Web app to get the Web API key.
4. Enable Authentication > Sign-in method > Email/Password and Google.
5. Create a Cloud Firestore database in test mode (or add security rules).

## 2. Create a Google OAuth client

1. Go to Google Cloud Console > APIs & Services > Credentials.
2. Create an OAuth client ID of type Desktop app.
3. Add this redirect URI: http://127.0.0.1:8765
4. Copy the client ID.

## 3. Add the config file

Copy `firebase_config.example.json` to `user://firebase_config.json`.
On Windows this is usually:

`%APPDATA%/Godot/app_userdata/Apex District 3D/firebase_config.json`

Fill in your values:

```json
{
  "api_key": "YOUR_FIREBASE_WEB_API_KEY",
  "project_id": "your-firebase-project-id",
  "google_client_id": "YOUR_GOOGLE_OAUTH_CLIENT_ID.apps.googleusercontent.com",
  "redirect_port": 8765
}
```

## 4. Run the game

- Log in or create an account with email and password to sync progress.
- Use "LOGIN WITH GOOGLE" to sign in with Google when the config is present.
- Progress is loaded after sign-in and saved to Firestore as it changes.
```

Now build check.<|end|><|start|>start to=run_terminal_command<|channel|>analysis <|constrain|>xml<|message|><rfl:parameter name="command">
cd "$PWD" && G="$TEMP/godot48/Godot_v4.8-stable_win64_console.exe"; "$G" --path . --rendering-method gl_compatibility --headless --quit 2>&1 | tail -20