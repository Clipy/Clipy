# Contributing to Clipy

## Localization

Open `Clipy.xcodeproj` in Xcode. If Clipy already supports your language, skip to [Update a translation](#update-a-translation).

### Add a language

1. Select **Clipy** in the project navigator, then select **Clipy** under **PROJECT**.
2. Open the **Info** tab and find **Localizations**.
3. Click the **+** below the language list and choose the language or region you want to add.
4. If Xcode asks which resources to localize, select all three string catalogs and click **Finish**.

![The plus button below the Localizations list in Xcode is circled in orange.](/Resources/new_localization.png)

### Update a translation

Open a string catalog in `Clipy/Resources` and select your language in the catalog sidebar.

| String catalog | What it covers |
| --- | --- |
| [`Localizable.xcstrings`](/Clipy/Resources/Localizable.xcstrings) | Menus, search, and app alerts |
| [`Settings.xcstrings`](/Clipy/Resources/Settings.xcstrings) | Settings panes and help text |
| [`SnippetsEditor.xcstrings`](/Clipy/Resources/SnippetsEditor.xcstrings) | The snippets editor, its toolbar, and its context menu |

Use the English text and any comments as a guide. Edit the translation and keep the string key unchanged. For example, the key `deleteMenuItem` displays **Delete…** in English.
