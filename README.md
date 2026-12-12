[![🇬🇧 English](https://img.shields.io/badge/🇬🇧%20English-lightcyan)](README.md) [![🇷🇺 Русский](https://img.shields.io/badge/🇷🇺%20Русский-white)](README.ru.md)

# Checksum List Comparer

**Checksum List Comparer** compares entries in checksum lists contained in `.sfv` (CRC-32), `.md5`, `.sha1`, `.sha256`, `.sha384`, `.sha512` files by hash value and generates a list for subsequent manual inspection of duplicate files and file integrity violations.

The utility is a standalone `.bat` file and does not require installation.

## 📖 Usage

### 🚀 Running Without Parameters

When run without parameters (for example, by double-clicking), the utility automatically searches the current directory for checksum files in supported formats.

### 🖱️ Drag-and-Drop

Checksum files can be dragged directly onto `ChecksumListComparer.bat`. Files in supported formats are automatically added to the comparison list.

### 💻 Running from the Command Line

The utility accepts command-line arguments, including paths to checksum files.

File paths can be specified using the `?` and `*` wildcards in the last path component.

## 🖥️ Interface

### 📋 Menu

When the utility is launched, an interactive menu is displayed:

![Menu](assets/menu.png)

The path to the checksum file is displayed above the menu. When multiple files are specified, their count is shown.

| Menu item                              | Description                                                                                           |
| -------------------------------------- | ----------------------------------------------------------------------------------------------------- |
| `[Start comparison]`                   | Starts checksum entries comparison. Used by default when the input is empty and `Enter` is pressed.   |
| `Full file path match`                 | Compare entries only when the full file paths match. Enabled by default.                              |
| `File name match`                      | Compare entries only when file names match, ignoring extensions.                                      |
| `File extension match`                 | Compare entries only when file extensions match.                                                      |
| `Directory name match`                 | Compare entries only when the names of the files' parent directories match.                           |
| `Include entries mask`                 | Compare entries only for files matching the specified mask. No mask is specified by default.          |
| `Exclude entries mask`                 | Compare entries only for files that do not match the specified mask. No mask is specified by default. |
| `Hash matches`                         | Sets logging of matching hashes. Enabled by default.                                                  |
| `Hash mismatches`                      | Sets logging of mismatching hashes. Enabled by default.                                               |
| `Unique entries`                       | Sets logging of unique entries. Enabled by default.                                                   |
| `Missing from certain files`           | Sets logging of missing entries from certain checksum files. Disabled by default.                     |
| `Path normalization`                   | Sets the path normalization for checksum entries. Disabled by default.                                |
| `Skip comparison within the same file` | Sets hash comparison to occur only between different checksum files. Disabled by default.             |
| `Checksum file path`                   | Sets the display mode for paths to checksum files. Only file names are displayed by default.          |
| `Review checksum files`                | Displays the list of all checksum files. Afterward, prompts the user to create a new list.            |
| `Exit`                                 | Exit the utility.                                                                                     |

When empty or invalid masks are specified, the filter will be reset.

Entry name masks are specified using the standard wildcard characters `*`, `?`, `[`, and `]`. The backtick `` ` `` is used to escape wildcard characters. The vertical bar `|` is used as the mask separator. If the mask contains a backslash `\`, it is applied to the full file path.

### 📝 Comparison Results

During the comparison, information about matching and mismatching hashes is displayed:

![Results](assets/results.png)

Entries placed in the same group have identical hashes. The line number in the checksum file is specified in square brackets.

When the operation is complete, the utility will prompt you to save the log to a text file.

## 💻 Command-line Options

The command-line syntax is as follows:

```cmd
ChecksumListComparer.bat [options, paths to checksum files] [-- paths to checksum files only]
```

| Option                            | Description                                                                                                         |
| --------------------------------- | ------------------------------------------------------------------------------------------------------------------- |
| `--`                              | Separator after which all options are interpreted as file paths.                                                    |
| `-s`, `--start`                   | Start checksum entries comparison without displaying the menu or prompting to save the log.                         |
| `-p`, `--skip-path-match`         | Skip the entries comparison condition that requires matching full file paths. This condition is enabled by default. |
| `-n`, `--name-match`              | Compare entries only when file names match, ignoring extensions.                                                    |
| `-e`, `--extension-match`         | Compare entries only when file extensions match.                                                                    |
| `-d`, `--directory-name-match`    | Compare entries only when the names of the files' parent directories match.                                         |
| `-m`, `--skip-matches`            | Disables logging of matching hashes. Enabled by default.                                                            |
| `-i`, `--skip-mismatches`         | Disables logging of mismatching hashes. Enabled by default.                                                         |
| `-u`, `--skip-unique`             | Disables logging of unique entries. Enabled by default.                                                             |
| `-g`, `--missing`                 | Enables logging of missing entries from certain checksum files. Disabled by default.                                |
| `-r`, `--path-normalization`      | Enables path normalization in checksum entries. Disabled by default.                                                |
| `-w`, `--skip-within-same-file`   | Enables hash comparison to occur only between different checksum files. Disabled by default.                        |
| `-f`, `--checksum-file-full-path` | Displays full paths to checksum files. Only file names are displayed by default.                                    |
| `-l`, `--save-log`                | Save the log without prompting for confirmation.                                                                    |
| `-q`, `--quiet`                   | Disable output of comparison results to the console.                                                                |
| `-b`, `--batch`                   | Disable screen clearing and pause.                                                                                  |
| `--include=$`                     | Perform comparison only for files matching the specified mask, where `$` is the mask value.                         |
| `--exclude=$`                     | Perform comparison only for files not matching the specified mask, where `$` is the mask value.                     |

### ⚠️ Command-line limitations

Paths and options containing spaces or special CMD command-line characters (for example, `|`, `&` and `^`) must be enclosed in quotation marks.

Relative paths are resolved relative to the current directory. When using UNC paths, the full path must be specified, as CMD does not support UNC paths as the current directory.

It is recommended to use a console font that supports Unicode characters.

### 💡 Command-line examples

Compare entries in `Movies.sha512` and `MoviesOld.sha512` without displaying the menu or logging matching hashes:

```cmd
ChecksumListComparer.bat --start --skip-matches Movies.sha512 MoviesOld.sha512
```

Compare entries for files with the `.mkv` and `.avi` extensions in `Movies.sha512` without displaying the menu:

```cmd
ChecksumListComparer.bat --start --include="*.mkv|*.avi" Movies.sha512
```

Compare entries in `Movies.sha512` and `MoviesOld.sha512` when their file names and extensions match, saving the log without displaying the menu or console results (grouping of short options):

```cmd
ChecksumListComparer.bat -snelq Movies.sha512 MoviesOld.sha512
```

### 🚦 Exit Codes

| Code  | Description                             |
| ----- | --------------------------------------- |
| `0`   | No errors.                              |
| `1`   | Files not found.                        |
| `2`   | Command-line error.                     |
| `4`   | Execution errors.                       |
| `8`   | Hashes mismatched.                      |
| `16`  | Unique entries found.                   |
| `32`  | Entries are missing from certain files. |
| `64`  | Entries for comparison not found.       |
| `128` | Error writing the log file.             |

Exit codes are bit flags and can be combined when multiple errors occur:

```text
8 + 16 + 32 = 56
```

## ⚙️ Technical Details

The utility is implemented as a standalone `.bat` file with an embedded PowerShell script.

A small part of the BAT file is responsible for launching PowerShell and passing the arguments.

The PowerShell part handles checksum processing and the main logic.

Checksum files encoded in UTF-8, UTF-16 with BOM, UTF-32 with BOM, and ANSI (the Windows code page set by language settings) are supported.

## 💻 Recommended System Requirements

Windows 10 with PowerShell 5.1 and .NET Framework 4.6.2 or later is recommended for running the utility.

## 📄 License

Standard MIT License. License information is available in the LICENSE file.
