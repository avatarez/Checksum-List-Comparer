<# :batBegin
@echo off
chcp 65001 >nul
setlocal DisableDelayedExpansion
set CMDARGS=%*
set "CURDIR=%CD%"
set "BATFILE=%~f0"
powershell -NoProfile -Command "& ([scriptblock]::Create([System.IO.File]::ReadAllText($env:BATFILE, [System.Text.Encoding]::UTF8)))"
exit /b %ERRORLEVEL%
:batEnd #>

Add-Type -TypeDefinition 'public class Win32LongName {
	[System.Runtime.InteropServices.DllImport("kernel32.dll", CharSet = System.Runtime.InteropServices.CharSet.Unicode, SetLastError = true)]
	public static extern uint GetLongPathNameW(string lpszShortPath, System.Text.StringBuilder lpszLongPath, uint cchBuffer);
}'

enum CompKey {
	Hash
	Path
	Name
	Extension
	DirectoryName
}

enum MaskMode {
	Include
	Exclude
}

$script:opt = [PSCustomObject]@{
	ShowMenu = $true
	Path = $true
	Name = $false
	Extension = $false
	DirectoryName = $false
	Include = @()
	Exclude = @()
	Matches = $true
	Mismatches = $true
	Unique = $true
	Missing = $false
	PathNormalization = $false
	SkipWithinSameFile = $false
	ChecksumFileFullPath = $false
	Log = $false
	LogMsg = $true
	Quiet = $false
	Batch = $false
}

$script:algorithms = @{
	'.sfv' = 'CRC32'
	'.md5' = 'MD5'
	'.sha1' = 'SHA1'
	'.sha256' = 'SHA256'
	'.sha384' = 'SHA384'
	'.sha512' = 'SHA512'
}

$script:ansi = [System.Text.Encoding]::GetEncoding([System.Globalization.CultureInfo]::CurrentCulture.TextInfo.ANSICodePage, [System.Text.EncoderExceptionFallback]::new(), [System.Text.DecoderExceptionFallback]::new())
$script:utf = [System.Text.UTF8Encoding]::new($false, $true)
$script:regexOpt = [System.Text.RegularExpressions.RegexOptions]::Compiled
$script:regexDupSep = [regex]::new('\\{2,}', $script:regexOpt)
$script:regexDrivePath = [regex]::new('^[a-zA-Z]:', $script:regexOpt)

function Show-Menu {
	$restart = $true
	while ($restart) {
		Invoke-ClearHost
		Write-Host '╔════════════════════════════════════╗'
		Write-Host '║ Сравнение списков контрольных сумм ║'
		Write-Host '╚════════════════════════════════════╝'
		Write-Host ''
		if ($script:files.Count -eq 0) {
			Write-Host 'Файлы контрольных сумм: Нет' -ForegroundColor Red
		} elseif ($script:files.Count -eq 1) {
			Write-Host ('Файл контрольных сумм: ' + (Remove-LongPrefix $script:files[0].FullName))
		} else {
			Write-Host ('Файлов контрольных сумм: ' + $script:files.Count)
		}
		Write-Host ''
		if ($script:files.Count -gt 0) {
			Write-Host '1.  [Начать сравнение]' -ForegroundColor Green
		} else {
			Write-Host '1.  [Начать сравнение]' -ForegroundColor DarkGreen
		}
		Write-Host ''
		if ($script:opt.Path) {
			Write-Host '2.  Совпадение полного пути к файлу: Да'
		} else {
			Write-Host '2.  Совпадение полного пути к файлу: Нет' -ForegroundColor DarkGray
		}
		if ($script:opt.Name) {
			Write-Host '3.  Совпадение имени файла: Да'
		} else {
			Write-Host '3.  Совпадение имени файла: Нет' -ForegroundColor DarkGray
		}
		if ($script:opt.Extension) {
			Write-Host '4.  Совпадение расширения файла: Да'
		} else {
			Write-Host '4.  Совпадение расширения файла: Нет' -ForegroundColor DarkGray
		}
		if ($script:opt.DirectoryName) {
			Write-Host '5.  Совпадение имени каталога: Да'
		} else {
			Write-Host '5.  Совпадение имени каталога: Нет' -ForegroundColor DarkGray
		}
		Write-Host ''
		if ($script:opt.Include) {
			Write-Host ('6.  Включить записи по маске: ' + (@(Get-NormalMask $script:opt.Include) -join '|'))
		} else {
			Write-Host '6.  Включить записи по маске: Нет' -ForegroundColor DarkGray
		}
		if ($script:opt.Exclude) {
			Write-Host ('7.  Исключить записи по маске: ' + (@(Get-NormalMask $script:opt.Exclude) -join '|'))
		} else {
			Write-Host '7.  Исключить записи по маске: Нет' -ForegroundColor DarkGray
		}
		Write-Host ''
		if ($script:opt.Matches) {
			Write-Host '8.  ' -NoNewline
			Write-Host 'Совпадения' -ForegroundColor Green -NoNewline
			Write-Host ' хэшей: Да'
		} else {
			Write-Host '8.  ' -ForegroundColor DarkGray -NoNewline
			Write-Host 'Совпадения' -ForegroundColor DarkGreen -NoNewline
			Write-Host ' хэшей: Нет' -ForegroundColor DarkGray
		}
		if ($script:opt.Mismatches) {
			Write-Host '9.  ' -NoNewline
			Write-Host 'Несовпадения' -ForegroundColor Red -NoNewline
			Write-Host ' хэшей: Да'
		} else {
			Write-Host '9.  ' -ForegroundColor DarkGray -NoNewline
			Write-Host 'Несовпадения' -ForegroundColor DarkRed -NoNewline
			Write-Host ' хэшей: Нет' -ForegroundColor DarkGray
		}
		if ($script:opt.Unique) {
			Write-Host '10. ' -NoNewline
			Write-Host 'Уникальные' -ForegroundColor Cyan -NoNewline
			Write-Host ' записи: Да'
		} else {
			Write-Host '10. ' -ForegroundColor DarkGray -NoNewline
			Write-Host 'Уникальные' -ForegroundColor DarkCyan -NoNewline
			Write-Host ' записи: Нет' -ForegroundColor DarkGray
		}
		if ($script:opt.Missing) {
			Write-Host '11. ' -NoNewline
			Write-Host 'Отсутствие' -ForegroundColor Magenta -NoNewline
			Write-Host ' в части файлов: Да'
		} else {
			Write-Host '11. ' -ForegroundColor DarkGray -NoNewline
			Write-Host 'Отсутствие' -ForegroundColor DarkMagenta -NoNewline
			Write-Host ' в части файлов: Нет' -ForegroundColor DarkGray
		}
		Write-Host ''
		if ($script:opt.PathNormalization) {
			Write-Host '12. Нормализация путей: Да'
		} else {
			Write-Host '12. Нормализация путей: Нет' -ForegroundColor DarkGray
		}
		if ($script:files.Count -gt 1) {
			if ($script:opt.SkipWithinSameFile) {
				Write-Host '13. Пропускать сравнение в одном файле: Да'
			} else {
				Write-Host '13. Пропускать сравнение в одном файле: Нет' -ForegroundColor DarkGray
			}
		} else {
			Write-Host '13. Пропускать сравнение в одном файле: Недоступно' -ForegroundColor DarkGray
		}
		if ($script:opt.ChecksumFileFullPath) {
			Write-Host '14. Путь к файлу контрольных сумм: Полный путь'
		} else {
			Write-Host '14. Путь к файлу контрольных сумм: Имя файла'
		}
		Write-Host ''
		Write-Host '15. Обзор файлов контрольных сумм'
		Write-Host ''
		Write-Host '0.  Выход'
		Write-Host ''
		$read = Read-Host 'Выберите пункт меню (0-15)'
		switch ($read.Trim()) {
			'' {
				$restart = $script:files.Count -eq 0
				break
			}
			'1' {
				$restart = $script:files.Count -eq 0
				break
			}
			'2' {
				$script:opt.Path = -not $script:opt.Path
				if ($script:opt.Path) {
					$script:opt.Name = $false
					$script:opt.Extension = $false
					$script:opt.DirectoryName = $false
				}
				break
			}
			'3' {
				$script:opt.Name = -not $script:opt.Name
				if ($script:opt.Name) { $script:opt.Path = $false }
				break
			}
			'4' {
				$script:opt.Extension = -not $script:opt.Extension
				if ($script:opt.Extension) { $script:opt.Path = $false }
				break
			}
			'5' {
				$script:opt.DirectoryName = -not $script:opt.DirectoryName
				if ($script:opt.DirectoryName) { $script:opt.Path = $false }
				break
			}
			'6' {
				Show-NewMask ([MaskMode]::Include)
				break
			}
			'7' {
				Show-NewMask ([MaskMode]::Exclude)
				break
			}
			'8' {
				$script:opt.Matches = -not $script:opt.Matches
				break
			}
			'9' {
				$script:opt.Mismatches = -not $script:opt.Mismatches
				break
			}
			'10' {
				$script:opt.Unique = -not $script:opt.Unique
				break
			}
			'11' {
				$script:opt.Missing = -not $script:opt.Missing
				break
			}
			'12' {
				$script:opt.PathNormalization = -not $script:opt.PathNormalization
				break
			}
			'13' {
				if ($script:files.Count -gt 1) { $script:opt.SkipWithinSameFile = -not $script:opt.SkipWithinSameFile }
				break
			}
			'14' {
				$script:opt.ChecksumFileFullPath = -not $script:opt.ChecksumFileFullPath
				break
			}
			'15' {
				Show-Paths
				break
			}
			'0' {
				exit 0
			}
		}
	}
}

function Show-NewMask {
	param(
		[MaskMode]$Mode
	)
	try {
		Write-Host ''
		$masks = @(Get-EntMask (Read-Host 'Маска записи') -ErrSkip)
	} catch {
		$masks = @()
	}
	switch ($Mode) {
		([MaskMode]::Include) {
			$script:opt.Include = $masks
			break
		}
		([MaskMode]::Exclude) {
			$script:opt.Exclude = $masks
			break
		}
	}
}

function Show-Paths {
	$restart = $true
	while ($restart) {
		$restart = $false
		Invoke-ClearHost
		Write-Host '╔════════════════════════════════════╗'
		Write-Host '║ Сравнение списков контрольных сумм ║'
		Write-Host '╚════════════════════════════════════╝'
		Write-Host ''
		if ($script:files.Count -eq 0) {
			Write-Host 'Файлы контрольных сумм: Нет' -ForegroundColor Red
		} elseif ($script:files.Count -eq 1) {
			Write-Host ('Файл контрольных сумм: ' + (Remove-LongPrefix $script:files[0].FullName))
		} else {
			Write-Host 'Файлы контрольных сумм:'
			foreach ($file in $script:files) { Write-Host (Remove-LongPrefix $file.FullName) }
		}
		Write-Host ''
		$ret = $true
		while ($ret) {
			Write-Host 'Задать новые файлы? (Да / ' -NoNewline
			Write-Host '[Нет]' -ForegroundColor Green -NoNewline
			$read = Read-Host ')'
			switch -Regex ($read.Trim()) {
				'^$' {
					$ret = $false
					break
				}
				'^(y|yes|д|да)$' {
					Write-Host ''
					$read = Read-Host 'Файлы контрольных сумм'
					if ($read) { Parse-Args $read -Files }
					$restart = $true
					$ret = $false
					break
				}
				'^(n|no|н|нет)$' {
					$ret = $false
					break
				}
			}
		}
	}
}

function Parse-Args {
	param(
		[string]$Arguments,
		[switch]$Files
	)
	$argList = @([regex]::Matches($Arguments, '(?:[^\s"]|"[^"]*")+') | ForEach-Object { $_.Value })
	if ($argList.Count -eq 0) { return }
	$argErr = $false
	$curExt = $null
	$fileArgs = [ordered]@{}
	$sep = $Files
	foreach ($argRaw in $argList) {
		$arg = $argRaw.Replace('"', '')
		if (-not $sep) {
			$argOpt = @()
			$argVal = $null
			if ($arg -eq '--') {
				$sep = $true
				continue
			} elseif ($arg -match '^(--[^=]+=)(.*)$') {
				$argOpt = @($Matches[1])
				$argVal = $Matches[2]
			} elseif ($arg -match '^--.+$') {
				$argOpt = @($arg)
			} elseif ($arg -match '^-(.+)$') {
				$argOpt = @($Matches[1].ToCharArray() | ForEach-Object { '-' + $_ })
			}
			if ($argOpt.Count -gt 0) {
				try {
					foreach ($opt in $argOpt) {
						switch -Regex ($opt) {
							'^(-s|--start)$' {
								$script:opt.ShowMenu = $false
								$script:opt.LogMsg = $false
								break
							}
							'^(-p|--skip-path-match)$' {
								$script:opt.Path = $false
								break
							}
							'^(-n|--name-match)$' {
								$script:opt.Path = $false
								$script:opt.Name = $true
								break
							}
							'^(-e|--extension-match)$' {
								$script:opt.Path = $false
								$script:opt.Extension = $true
								break
							}
							'^(-d|--directory-name-match)$' {
								$script:opt.Path = $false
								$script:opt.DirectoryName = $true
								break
							}
							'^(-m|--skip-matches)$' {
								$script:opt.Matches = $false
								break
							}
							'^(-i|--skip-mismatches)$' {
								$script:opt.Mismatches = $false
								break
							}
							'^(-u|--skip-unique)$' {
								$script:opt.Unique = $false
								break
							}
							'^(-g|--missing)$' {
								$script:opt.Missing = $true
								break
							}
							'^(-r|--path-normalization)$' {
								$script:opt.PathNormalization = $true
								break
							}
							'^(-w|--skip-within-same-file)$' {
								$script:opt.SkipWithinSameFile = $true
								break
							}
							'^(-f|--checksum-file-full-path)$' {
								$script:opt.ChecksumFileFullPath = $true
								break
							}
							'^(-l|--save-log)$' {
								$script:opt.LogMsg = $false
								$script:opt.Log = $true
								break
							}
							'^(-q|--quiet)$' {
								$script:opt.Quiet = $true
								break
							}
							'^(-b|--batch)$' {
								$script:opt.Batch = $true
								break
							}
							'^--include=$' {
								$script:opt.Include = @(Get-EntMask $argVal)
								break
							}
							'^--exclude=$' {
								$script:opt.Exclude = @(Get-EntMask $argVal)
								break
							}
							default { throw }
						}
					}
				} catch {
					Write-Host ('Недопустимый параметр: ' + $argRaw) -ForegroundColor Red
					$argErr = $true
				}
				continue
			}
		}
		try {
			$argObjects = @()
			if ((Remove-LongPrefix $arg) -match '[*?]') {
				$argName = [System.IO.Path]::GetFileName($arg)
				$argDir = [System.IO.Path]::GetDirectoryName($arg)
				if (-not $argDir) { $argDir = $script:curDir }
				$argDir = Get-LongPath $argDir
				$argObjects = @(Get-ChildItem -LiteralPath $argDir -Filter $argName -File -Force -ErrorAction SilentlyContinue)
			} else {
				$argName = Get-LongPath $arg
				$argObjects = @(Get-Item -LiteralPath $argName -Force -ErrorAction SilentlyContinue | Where-Object { -not $_.PSIsContainer })
			}
			if ($argObjects.Count -eq 0) { throw }
			foreach ($argObj in $argObjects) {
				$argName = Add-LongPrefix $argObj.FullName
				$argExt = $argObj.Extension
				if ($null -ne $curExt) {
					if ($argExt -eq $curExt) {
						$fileArgs[$argName] = $argObj
					} else {
						Write-Host ('Различный формат: ' + (Remove-LongPrefix $argName)) -ForegroundColor Red
						$argErr = $true
					}
				} elseif ($script:algorithms.ContainsKey($argObj.Extension)) {
					$curExt = $argExt
					$fileArgs[$argName] = $argObj
				} else {
					Write-Host ('Неподдерживаемый формат: ' + (Remove-LongPrefix $argName)) -ForegroundColor Red
					$argErr = $true
				}
			}
		} catch {
			Write-Host ('Путь не найден: ' + $argRaw) -ForegroundColor Red
			$argErr = $true
		}
	}
	if ($argErr) {
		Invoke-Pause
		if (-not $Files) { exit 2 }
	}
	if ($fileArgs.Count -gt 0) { $script:files = @($fileArgs.Values) }
}

function Add-LongPrefix {
	param(
		[string]$Path
	)
	if ($Path.StartsWith('\\.\', [System.StringComparison]::Ordinal)) {
		return $Path
	} elseif ($Path.StartsWith('\\?\', [System.StringComparison]::Ordinal)) {
		return $Path
	} elseif ($Path.StartsWith('\\', [System.StringComparison]::Ordinal)) {
		return '\\?\UNC\' + $Path.Substring(2)
	} else {
		return '\\?\' + $Path
	}
}

function Remove-LongPrefix {
	param(
		[string]$Path
	)
	if ($Path.StartsWith('\\.\', [System.StringComparison]::Ordinal)) {
		return $Path
	} elseif ($Path.StartsWith('\\?\UNC\', [System.StringComparison]::OrdinalIgnoreCase)) {
		return '\\' + $Path.Substring(8)
	} elseif ($Path.StartsWith('\\?\', [System.StringComparison]::Ordinal)) {
		return $Path.Substring(4)
	} else {
		return $Path
	}
}

function Get-LongPath {
	param(
		[string]$Path
	)
	return Add-LongPrefix ([System.IO.Path]::GetFullPath($Path))
}

function Get-NormalPath {
	param(
		[string]$Path
	)
	if (-not $script:opt.PathNormalization) { return $Path }
	$normal = Remove-LongPrefix $Path.Replace('/', '\')
	$parents = $false
	$absolutePath = $false
	$uncPath = $normal.StartsWith('\\', [System.StringComparison]::Ordinal)
	$normal = $script:regexDupSep.Replace($normal, '\')
	if ($uncPath) {
		$normal = '\' + $normal
		$root = Remove-LongPrefix ([System.IO.Path]::GetPathRoot((Add-LongPrefix $normal)))
		if ($normal -eq $root) { return $root }
		$root = $root.TrimEnd('\') + '\'
		$relative = $normal.Substring($root.Length).TrimStart('\')
		$absolutePath = $true
	} elseif ($script:regexDrivePath.IsMatch($normal)) {
		$root = (Remove-LongPrefix ([System.IO.Path]::GetPathRoot((Add-LongPrefix $normal)))).TrimEnd('\') + '\'
		if ($normal -eq $root) { return $root }
		if ($normal.StartsWith($root, [System.StringComparison]::OrdinalIgnoreCase)) {
			$relative = $normal.Substring($root.Length).TrimStart('\')
			$absolutePath = $true
		} elseif ($normal.StartsWith($root.Substring(0, 2), [System.StringComparison]::OrdinalIgnoreCase)) {
			$root = $root.Substring(0, 2)
			$relative = $normal.Substring(2)
			$parents = $true
		}
	} elseif ($normal.StartsWith('\', [System.StringComparison]::Ordinal)) {
		$root = '\'
		$relative = $normal.TrimStart('\')
	} else {
		$root = ''
		$relative = $normal
		$parents = $true
	}
	if (-not $relative) { return $root }
	$segments = [System.Collections.Generic.List[string]]::new()
	foreach ($segm in $relative.Split('\', [System.StringSplitOptions]::RemoveEmptyEntries)) {
		if ($segm -ne '.') {
			if ($segm -eq '..') {
				if (($segments.Count -gt 0) -and ($segments[$segments.Count - 1] -ne '..')) {
					$segments.RemoveAt($segments.Count - 1)
				} elseif ($parents) {
					$segments.Insert(0, '..')
				}
			} else {
				$segments.Add($segm)
			}
		}
	}
	$relative = $segments -join '\'
	if ($absolutePath) {
		return Remove-LongPrefix (Get-LongName (Add-LongPrefix ($root + $relative)))
	} else {
		return $root + $relative
	}
}

function Get-LongName {
	param(
		[string]$Path
	)
	if (-not $Path.Contains('~')) { return $Path }
	$buffer = [System.Text.StringBuilder]::new(32767)
	$length = [Win32LongName]::GetLongPathNameW($Path, $buffer, $buffer.Capacity)
	if (($length -gt 0) -and ($length -lt $buffer.Capacity)) { return $buffer.ToString() }
	return $Path
}

function Get-CurrentEncoding {
	param(
		[string]$Path
	)
	$reader = $null
	try {
		$reader = [System.IO.StreamReader]::new($Path, $script:utf, $true)
		[void]$reader.ReadToEnd()
		return $reader.CurrentEncoding
	} catch [System.Text.DecoderFallbackException] {
		return $script:ansi
	} finally {
		if ($reader) { $reader.Dispose() }
	}
}

function Get-CompKeys {
	$compKeys = [System.Collections.Generic.List[CompKey]]::new()
	if ($script:opt.Name -or $script:opt.Extension -or $script:opt.DirectoryName) {
		if ($script:opt.Name) { $compKeys.Add([CompKey]::Name) }
		if ($script:opt.Extension) { $compKeys.Add([CompKey]::Extension) }
		if ($script:opt.DirectoryName) { $compKeys.Add([CompKey]::DirectoryName) }
	} elseif ($script:opt.Path) {
		$compKeys.Add([CompKey]::Path)
	} else {
		$compKeys.Add([CompKey]::Hash)
	}
	return $compKeys
}

function Get-CompKeyValue {
	param(
		[object]$Ent,
		[CompKey]$Key
	)
	switch ($Key) {
		([CompKey]::Hash) { return $Ent.Hash }
		([CompKey]::Path) { return $Ent.Normal }
		([CompKey]::Name) { return [System.IO.Path]::GetFileNameWithoutExtension($Ent.Normal) }
		([CompKey]::Extension) { return [System.IO.Path]::GetExtension($Ent.Normal) }
		([CompKey]::DirectoryName) { return [System.IO.Path]::GetFileName([string][System.IO.Path]::GetDirectoryName($Ent.Normal)) }
	}
}

function Get-CompEntName {
	param(
		[object]$Ent,
		[switch]$Unique
	)
	if ($script:opt.Name -or $script:opt.Extension -or $script:opt.DirectoryName) {
		$name = if ($script:opt.Name) { [System.IO.Path]::GetFileNameWithoutExtension($Ent.Normal) } else { '*' }
		$extension = if ($script:opt.Extension) { [System.IO.Path]::GetExtension($Ent.Normal) } else { '.*' }
		$directoryName = if ($script:opt.DirectoryName) { [System.IO.Path]::GetFileName([string][System.IO.Path]::GetDirectoryName($Ent.Normal)).TrimEnd('\') + '\' } else { '' }
		if ($Unique) {
			return 'Уникальное имя файла: ' + $directoryName + $name + $extension
		} else {
			return 'Имя файла: ' + $directoryName + $name + $extension
		}
	} elseif ($script:opt.Path) {
		if ($Unique) {
			return 'Уникальный путь: ' + $Ent.Normal
		} else {
			return 'Путь: ' + $Ent.Normal
		}
	} else {
		if ($Unique) {
			return 'Уникальный хэш: ' + $Ent.Hash
		} else {
			return 'Хэш: ' + $Ent.Hash
		}
	}
}

function Get-CompStat {
	param(
		[object[]]$Entries
	)
	$stat = [PSCustomObject]@{
		Processed = 0
		Partially = 0
		Unique = 0
		Matched = 0
		Mismatched = 0
		Missing = 0
	}
	foreach ($ent in $Entries) {
		if ($ent.Processed) { $stat.Processed++ }
		if ($ent.Matched) {
			if ($ent.Mismatched) {
				$stat.Partially++
			} else {
				$stat.Matched++
			}
		} elseif ($ent.Mismatched) {
			$stat.Mismatched++
		}
		if ($ent.Unique) { $stat.Unique++ }
		if ($ent.Missing) { $stat.Missing++ }
	}
	return $stat
}

function Get-EntMask {
	param(
		[string]$Value,
		[switch]$ErrSkip
	)
	$masks = [ordered]@{}
	foreach ($mask in $Value.Split('|', [System.StringSplitOptions]::RemoveEmptyEntries)) {
		try {
			[void]('' -like $mask)
			$masks[$mask] = $null
		} catch {
			if (-not $ErrSkip) { throw }
		}
	}
	if ($masks.Count -eq 0) { throw }
	return $masks.Keys
}

function Get-NormalMask {
	param(
		[string[]]$Masks
	)
	if (-not $script:opt.PathNormalization) { return $Masks }
	return $Masks | ForEach-Object { $_.Replace('/', '\') }
}

function Test-EntMask {
	param(
		[string]$Path,
		[string[]]$Masks
	)
	$match = $false
	$sep = [char[]]'/\'
	foreach ($mask in $Masks) {
		if ($mask.IndexOfAny($sep) -ge 0) {
			$match = $Path -like $mask
		} else {
			$match = [System.IO.Path]::GetFileName($Path) -like $mask
		}
		if ($match) { break }
	}
	return $match
}

function Write-Log {
	param(
		[string]$Value,
		[ConsoleColor]$ForegroundColor,
		[DateTime]$Time,
		[switch]$NoHost
	)
	if (-not ($script:opt.Quiet -or $NoHost)) {
		if ($PSBoundParameters.ContainsKey('ForegroundColor')) {
			Write-Host $Value -ForegroundColor $ForegroundColor
		} else {
			Write-Host $Value
		}
	}
	if ($Value) {
		if (-not $PSBoundParameters.ContainsKey('Time')) { $Time = Get-Date }
		$script:log.Add('[' + $Time.ToString('yyyy-MM-dd HH:mm:ss.fff') + '] ' + $Value)
	} else {
		$script:log.Add('')
	}
}

function Write-Err {
	param(
		[object]$Err
	)
	$errMsg = $null
	if ($Err.Exception -and $Err.Exception.InnerException) { $errMsg = $Err.Exception.InnerException.Message }
	if (-not $errMsg) { $errMsg = $Err.ToString() }
	Write-Log ('Ошибка выполнения: ' + $errMsg) -ForegroundColor Red
	$script:err++
}

function Invoke-ClearHost {
	if ($script:opt.Batch) {
		Write-Host ''
	} else {
		Clear-Host
	}
}

function Invoke-Pause {
	if (-not $script:opt.Batch) {
		Write-Host ''
		pause
	}
}

$script:start = Get-Date
$script:curDir = Add-LongPrefix $env:CURDIR
$script:err = 0
$script:files = @()
Parse-Args $env:CMDARGS
if ($script:files.Count -eq 0) {
	$script:files = @(Get-ChildItem -LiteralPath $script:curDir -File -Force -ErrorAction SilentlyContinue |
		Where-Object { $script:algorithms.ContainsKey($_.Extension) } |
		Group-Object -Property Extension |
		Select-Object -First 1 -ExpandProperty Group
	)
}
if ($script:opt.ShowMenu) {
	Show-Menu
	$script:start = Get-Date
}
if ($script:files.Count -eq 0) {
	Write-Host 'Файлы контрольных сумм не найдены!' -ForegroundColor Red
	Write-Host 'Поддерживаемые форматы файлов: .sfv, .md5, .sha1, .sha256, .sha384, .sha512' -ForegroundColor Red
	Invoke-Pause
	exit 1
}
if ($script:files.Count -eq 1) { $script:opt.SkipWithinSameFile = $false }
Invoke-ClearHost
$script:log = [System.Collections.Generic.List[string]]::new()
Write-Log 'Начало сравнения' -Time $script:start -NoHost
Write-Log '' -NoHost
$regexPatterns = @{
	'.sfv' = [regex]::new('^(.*?)\s+([a-fA-F0-9]{8})$', $script:regexOpt)
	'.md5' = [regex]::new('^([a-fA-F0-9]{32})\s+\*?(.*)$', $script:regexOpt)
	'.sha1' = [regex]::new('^([a-fA-F0-9]{40})\s+\*?(.*)$', $script:regexOpt)
	'.sha256' = [regex]::new('^([a-fA-F0-9]{64})\s+\*?(.*)$', $script:regexOpt)
	'.sha384' = [regex]::new('^([a-fA-F0-9]{96})\s+\*?(.*)$', $script:regexOpt)
	'.sha512' = [regex]::new('^([a-fA-F0-9]{128})\s+\*?(.*)$', $script:regexOpt)
}
$script:opt.Include = @(Get-NormalMask $script:opt.Include)
$script:opt.Exclude = @(Get-NormalMask $script:opt.Exclude)
$compFiles = [System.Collections.Generic.List[Object]]::new()
$entries = [System.Collections.Generic.List[Object]]::new()
foreach ($file in $script:files) {
	$fileEntries = [System.Collections.Generic.List[Object]]::new()
	$filePath = Add-LongPrefix $file.FullName
	$fileName = if ($script:opt.ChecksumFileFullPath) { Remove-LongPrefix $filePath } else { $file.Name }
	$fileExt = $file.Extension
	$fileStat = [PSCustomObject]@{
		Lines = 0
		Entries = 0
		Skipped = 0
	}
	$algorithm = $script:algorithms[$fileExt]
	$pattern = $regexPatterns[$fileExt]
	try {
		$encoding = Get-CurrentEncoding $filePath
		foreach ($line in [System.IO.File]::ReadLines($filePath, $encoding)) {
			$fileStat.Lines++
			$path = $null
			$hash = $null
			$match = $pattern.Match($line)
			if ($match.Success) {
				if ($algorithm -eq 'CRC32') {
					if (-not $line.TrimStart().StartsWith(';', [System.StringComparison]::Ordinal)) {
						$path = $match.Groups[1].Value
						$hash = $match.Groups[2].Value
					}
				} else {
					$hash = $match.Groups[1].Value
					$path = $match.Groups[2].Value
				}
			}
			if ($path) {
				$fileStat.Entries++
				$normal = Get-NormalPath $path
				if (($script:opt.Include.Count -gt 0) -and (-not (Test-EntMask $normal $script:opt.Include))) { continue }
				if (($script:opt.Exclude.Count -gt 0) -and (Test-EntMask $normal $script:opt.Exclude)) { continue }
				$fileEntries.Add([PSCustomObject]@{
					FilePath = $filePath
					FileName = $fileName
					Line = $fileStat.Lines
					Path = $path
					Normal = $normal
					Hash = $hash
					Processed = $false
					Matched = $false
					Mismatched = $false
					Unique = $false
					Missing = $false
				})
			}
		}
		Write-Log ('Файл контрольных сумм: ' + $fileName)
		if ($fileStat.Entries) {
			Write-Log ('Найдено записей: ' + $fileStat.Entries)
			$entries.AddRange($fileEntries)
			$compFiles.Add($file)
		} else {
			Write-Log 'Записи не найдены!' -ForegroundColor Yellow
		}
		$fileStat.Skipped = $fileStat.Lines - $fileStat.Entries
		if ($fileStat.Skipped) { Write-Log ('Пропущено строк: ' + $fileStat.Skipped) }
	} catch {
		Write-Err $_
		Write-Log ('Не удалось обработать файл контрольных сумм: ' + $fileName) -ForegroundColor Red
	}
	Write-Log ''
}
if ($entries.Count -gt 0) {
	$filesCount = $compFiles.Count
	$compKeys = @(Get-CompKeys)
	$compKeysCount = $compKeys.Count
	$compKeysTree = @{}
	$compGroups = [System.Collections.Generic.List[Object]]::new()
	foreach ($ent in $entries) {
		$group = $compKeysTree
		for ($idx = 0; $idx -lt $compKeysCount; $idx++) {
			$key = Get-CompKeyValue $ent $compKeys[$idx]
			if ($idx -eq ($compKeysCount - 1)) {
				if (-not $group.Contains($key)) {
					$group[$key] = [System.Collections.Generic.List[Object]]::new()
					$compGroups.Add($group[$key])
				}
				$group[$key].Add($ent)
			} else {
				if (-not $group.Contains($key)) { $group[$key] = @{} }
				$group = $group[$key]
			}
		}
	}
	foreach ($group in $compGroups) {
		$filesContains = @{}
		$hasMissing = $false
		if ($group.Count -eq 1) {
			$ent = $group[0]
			$filesContains[$ent.FilePath] = $null
			$hasMissing = $filesCount -gt 1
			$ent.Processed = $true
			$ent.Unique = $true
			$ent.Missing = $hasMissing
			if ($script:opt.Unique) {
				Write-Log (Get-CompEntName $ent -Unique) -ForegroundColor Cyan
				Write-Log ('  Файл контрольных сумм: ' + $ent.FileName) -ForegroundColor Cyan
				Write-Log ('  [{0}] {1}' -f $ent.Line, $ent.Path) -ForegroundColor DarkCyan
			} elseif ($hasMissing -and $script:opt.Missing) {
				Write-Log (Get-CompEntName $ent -Unique) -ForegroundColor Magenta
			} else {
				continue
			}
		} else {
			$hashGroups = [ordered]@{}
			foreach ($ent in $group) {
				$filePath = $ent.FilePath
				$hash = $ent.Hash
				if (-not $hashGroups.Contains($hash)) { $hashGroups[$hash] = [ordered]@{} }
				$fileGroups = $hashGroups[$hash]
				if (-not $fileGroups.Contains($filePath)) { $fileGroups[$filePath] = [System.Collections.Generic.List[Object]]::new() }
				$fileGroups[$filePath].Add($ent)
				$filesContains[$filePath] = $null
			}
			if ($script:opt.SkipWithinSameFile -and ($filesContains.Count -eq 1)) { continue }
			$hasMissing = $filesCount -gt $filesContains.Count
			$hashCount = $hashGroups.Count
			$groupsMismatched = $hashCount -gt 1
			$groupsMatched = $false
			foreach ($fileGroups in $hashGroups.Values) {
				$groupMatched = $fileGroups.Count -gt 1
				if (-not $groupMatched) {
					foreach ($entGroup in $fileGroups.Values) {
						if ($entGroup.Count -gt 1) {
							$groupMatched = $true
							break
						}
					}
				}
				if ($groupMatched) { $groupsMatched = $true }
				foreach ($entGroup in $fileGroups.Values) {
					foreach ($ent in $entGroup) {
						$ent.Processed = $true
						$ent.Matched = $groupMatched
						$ent.Mismatched = $groupsMismatched
						$ent.Missing = $hasMissing
					}
				}
			}
			$showComp = $true
			if ($groupsMatched -and $groupsMismatched -and ($script:opt.Matches -or $script:opt.Mismatches)) {
				$color = [ConsoleColor]::Yellow
			} elseif ($groupsMatched -and $script:opt.Matches) {
				$color = [ConsoleColor]::Green
			} elseif ($groupsMismatched -and $script:opt.Mismatches) {
				$color = [ConsoleColor]::Red
			} elseif ($hasMissing -and $script:opt.Missing) {
				$color = [ConsoleColor]::Magenta
				$showComp = $false
			} else {
				continue
			}
			$fileName = Get-CompEntName $group[0]
			if ($null -ne $fileName) { Write-Log $fileName -ForegroundColor $color }
			if ($showComp) {
				Write-Log ('Сравнено записей: ' + $group.Count) -ForegroundColor $color
				for ($idx = 0; $idx -lt $hashCount; $idx++) {
					$fileGroups = $hashGroups[$idx]
					$groupMatched = $fileGroups[0][0].Matched
					$groupMismatched = $fileGroups[0][0].Mismatched
					if ($groupMatched -and $groupMismatched -and ($script:opt.Matches -or $script:opt.Mismatches)) {
						$color = [ConsoleColor]::Yellow
						$darkColor = [ConsoleColor]::DarkYellow
					} elseif ($groupMatched -and $script:opt.Matches) {
						$color = [ConsoleColor]::Green
						$darkColor = [ConsoleColor]::DarkGreen
					} elseif ($groupMismatched -and $script:opt.Mismatches) {
						$color = [ConsoleColor]::Red
						$darkColor = [ConsoleColor]::DarkRed
					} else {
						continue
					}
					Write-Log ('Группа {0}/{1}' -f ($idx + 1), $hashCount) -ForegroundColor $color
					foreach ($entGroup in $fileGroups.Values) {
						Write-Log ('  Файл контрольных сумм: ' + $entGroup[0].FileName) -ForegroundColor $color
						foreach ($ent in $entGroup) {
							Write-Log ('  [{0}] {1}' -f $ent.Line, $ent.Path) -ForegroundColor $darkColor
						}
					}
				}
			}
		}
		if ($hasMissing -and $script:opt.Missing) {
			Write-Log 'Отсутствует в файлах контрольных сумм:' -ForegroundColor Magenta
			foreach ($file in $compFiles) {
				$filePath = Add-LongPrefix $file.FullName
				if (-not $filesContains.Contains($filePath)) {
					$fileName = if ($script:opt.ChecksumFileFullPath) { Remove-LongPrefix $filePath } else { $file.Name }
					Write-Log ('  ' + $fileName) -ForegroundColor Magenta
				}
			}
		}
		Write-Log ''
	}
}
Write-Log 'Сравнение завершено!'
Write-Log ''
$exit = 0
if ($script:err) {
	Write-Log ('Ошибок выполнения: ' + $script:err) -ForegroundColor Red
	Write-Log ''
	$exit = $exit -bor 4
}
$stat = Get-CompStat $entries
if ($stat.Processed) {
	Write-Log ('Обработано записей: ' + $stat.Processed)
	if ($stat.Matched -and $script:opt.Matches) {
		Write-Log ('Совпало хэшей: ' + $stat.Matched) -ForegroundColor Green
	}
	if ($stat.Partially) {
		if ($script:opt.Matches -or $script:opt.Mismatches) { Write-Log ('Частично совпало хэшей: ' + $stat.Partially) -ForegroundColor Yellow }
		$exit = $exit -bor 8
	}
	if ($stat.Mismatched) {
		if ($script:opt.Mismatches) { Write-Log ('Не совпало хэшей: ' + $stat.Mismatched) -ForegroundColor Red }
		$exit = $exit -bor 8
	}
	if ($stat.Unique) {
		if ($script:opt.Unique) { Write-Log ('Уникальных записей: ' + $stat.Unique) -ForegroundColor Cyan }
		$exit = $exit -bor 16
	}
	if ($stat.Missing) {
		if ($script:opt.Missing) { Write-Log ('Отсутствуют в части файлов: ' + $stat.Missing) -ForegroundColor Magenta }
		$exit = $exit -bor 32
	}
} else {
	Write-Log 'Записи для сравнения не найдены!' -ForegroundColor Yellow
	$exit = $exit -bor 64
}
$finalPause = $true
if ($script:opt.LogMsg) {
	Write-Host ''
	$ret = $true
	while ($ret) {
		Write-Host 'Сохранить журнал? (Да / ' -NoNewline
		Write-Host '[Нет]' -ForegroundColor Green -NoNewline
		$read = Read-Host ')'
		switch -Regex ($read.Trim()) {
			'^$' {
				$script:opt.Log = $false
				$ret = $false
				break
			}
			'^(y|yes|д|да)$' {
				$script:opt.Log = $true
				$ret = $false
				break
			}
			'^(n|no|н|нет)$' {
				$script:opt.Log = $false
				$ret = $false
				break
			}
		}
	}
	$finalPause = $false
}
if ($script:opt.Log) {
	Write-Host ''
	$tempFile = [System.IO.Path]::Combine($script:curDir, 'Comparison_Log_' + [System.Guid]::NewGuid().ToString('N') + '.tmp')
	$logIdx = 0
	$logName = 'Comparison_Log_' + $script:start.ToString('yyyy-MM-dd_HH-mm-ss')
	$logFile = [System.IO.Path]::Combine($script:curDir, $logName + '.txt')
	try {
		[System.IO.File]::WriteAllLines($tempFile, $script:log, $script:utf)
		while ($true) {
			try {
				[System.IO.File]::Move($tempFile, $logFile)
				break
			} catch [System.IO.IOException] {
				if ([System.IO.File]::Exists($logFile)) {
					$logIdx++
					$logFile = [System.IO.Path]::Combine($script:curDir, $logName + ' (' + $logIdx + ').txt')
				} else {
					throw
				}
			}
		}
		Write-Host ('Журнал сохранён в файл: ' + (Remove-LongPrefix $logFile))
	} catch {
		Write-Err $_
		Write-Host 'Не удалось сохранить журнал!' -ForegroundColor Red
		$exit = $exit -bor 128
	} finally {
		if ([System.IO.File]::Exists($tempFile)) {
			try { [System.IO.File]::Delete($tempFile) } catch {}
		}
	}
	$finalPause = $true
}
if ($finalPause) { Invoke-Pause }
exit $exit
