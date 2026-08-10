// Firefox preferences — reproducible form of the two `about:config` edits.
//
// Copy this file into the active profile directory:
//   %APPDATA%\Mozilla\Firefox\Profiles\<hash>.default-release\user.js
// Firefox must be CLOSED when you copy it; it reads user.js at startup and the
// values then override anything set through about:config for that session.
//
// Equivalent manual route: about:config -> search the pref name -> set to false.

// Disable the built-in page translation feature entirely.
user_pref("browser.translations.enable", false);

// Belt and braces: also suppress the "translate this page?" popup.
// Redundant while the line above is false, kept because the original note listed both.
user_pref("browser.translations.automaticallyPopup", false);
