# BeneNote++

A simple tabbed text editor for macOS that never loses your unsaved text. Inspired by Notepad++.

[Download for macOS (.dmg)](https://github.com/benedeksebok/benenote/releases)

![The BeneNote++ main window in the dark theme: three tabs, line numbers beside the text and the status bar at the bottom](screenshots/BeneNote++%20screenshot%2001.png)

## Features

- **Tabs** that can be rearranged by dragging. An orange dot marks the files with unsaved changes.
- **Nothing is lost when you quit:** the app closes without asking, and next time every tab comes back, with unsaved changes and never saved texts included. Your files change only when you save them. The backup is also written while you type, so it survives a crash.
- **Dark and light themes.** The dark theme colors the frame of the window, and the text stays on a light, paper-like page.
- **Syntax highlighting** for more than 20 languages, chosen by the file extension.
- **Markdown preview:** the eye button on the tab bar shows a Markdown file formatted, with tables, task lists and images. The pencil goes back to the text.
- **Web links** open in your default browser when you double-click them in the text. They are colored and underlined, which can be switched off (View menu).
- **Line numbers** and a **status bar** with the language, the length, the cursor position, the line endings and the encoding.
- **Word wrap** that can be switched on and off (View menu).
- **Find and replace** (⌘F, ⌥⌘F).
- **Files stay as they were:** the encoding (UTF-8, UTF-16, Windows-1250) and the line endings (LF, CR LF, CR) are kept when saving.
- **Changes made by other apps** are noticed: unmodified tabs are refreshed, and the app asks before it overwrites a newer version.

![HTML code with syntax highlighting in the light theme](screenshots/BeneNote++%20screenshot%2002.png)

### Markdown preview

Click the eye button, or press ⇧⌘V, to see a Markdown file as a finished page. The picture shows the same file both ways: its text on the left, its preview on the right.

![Two screenshots of the same Markdown file, cut and joined: its text with colored headings, and its preview with a table and a task list](docs/images/markdown.webp)

### Highlighted languages

- **Programming:** Python, JavaScript, TypeScript, Swift, C, C++, Objective-C, C#, Java, Kotlin, Go, Rust, PHP, Ruby, SQL, Shell and Windows Batch
- **Web and data:** HTML (with the CSS and JavaScript in it), XML, CSS, SCSS, JSON, YAML, TOML, INI and Markdown

## Installation

Requirements: macOS 13 or later on a Mac with Apple silicon. On an Intel Mac, [build it from source](#building).

1. Download the `.dmg` file from the [releases page](https://github.com/benedeksebok/benenote/releases), open it and drag BeneNote++ to the Applications folder.
2. The app is not notarized by Apple, so macOS blocks it the first time. Try to open it once, then go to System Settings › Privacy & Security and click **Open Anyway**.

## Usage

Open files with ⌘O, by dropping them on the window, or from Finder with **Open With**. To always open a file type with BeneNote++, select such a file in Finder, press ⌘I, choose the app under **Open with** and click **Change All…**.

| Key or mouse | Action |
|---|---|
| ⌘N, or double-click on the empty part of the tab bar | new tab |
| ⌘O | open files |
| ⌘S / ⇧⌘S | save / save as |
| ⌘W, or middle-click on a tab | close tab |
| ⌃Tab / ⌃⇧Tab | next / previous tab |
| right-click on a tab | close it, or show the file in Finder |
| double-click on a web address | open it in the default browser |
| ⌘Z / ⇧⌘Z | undo / redo |
| ⌘F / ⌥⌘F | find / find and replace |
| ⌘G / ⇧⌘G | next / previous match |
| ⇧⌘V, or the eye / pencil button | Markdown preview on / off |
| ⇧⌘D, or the moon / sun button | switch between the dark and light themes |

## Building

Requirements: macOS 13 or later, Xcode Command Line Tools. No external dependencies.

```sh
./build_app.sh             # dist/BeneNote++.app
./build_app.sh --dmg       # also makes dist/BeneNote++.dmg
./build_app.sh --install   # also copies the app to /Applications
./run_tests.sh             # tests for encodings, tabs, the session, the themes, the Markdown preview and syntax highlighting
```

The app is built for the processor of the Mac you build it on.

## Good to know

- The open tabs and the unsaved texts are stored on your Mac, unencrypted, in `~/Library/Application Support/BeneNote++`.
- The language cannot be chosen by hand yet: a new tab is plain text until you save it with a file extension.
- The Markdown preview does not run scripts. Images linked from the web (https) are downloaded when the preview is shown.
- Files over 5 million characters open without syntax highlighting.
- macOS asks for permission the first time you open files from the Desktop, Documents or Downloads folder or from an external drive.

## License

This project is available under the [MIT License](LICENSE).

BeneNote++ is an independent project. It is not affiliated with Notepad++ and contains none of its code.
