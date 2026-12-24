Get-CimInstance Win32_Process | Where-Object { $_.CommandLine -match 'sdkmanager|gradlew|flutter_tools' } | ForEach-Object {
  "{0} :: {1}" -f $_.ProcessId, ($_.CommandLine.Substring(0, [Math]::Min(120, $_.CommandLine.Length)))
}
