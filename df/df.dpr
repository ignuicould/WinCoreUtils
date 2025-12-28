program df;

{$APPTYPE CONSOLE}

uses
  System.SysUtils,
  Windows;

function DriveTypeToStr(DriveType: UINT): string;
begin
  case DriveType of
    DRIVE_FIXED: Result := 'fixed';
    DRIVE_REMOVABLE: Result := 'removable';
    DRIVE_REMOTE: Result := 'network';
  else
    Result := 'other';
  end;
end;

procedure GetVolumeInfo(const Drive: string; out VolLabel, FileSystem: string);
var
  VolumeName: array[0..MAX_PATH] of Char;
  FileSystemName: array[0..MAX_PATH] of Char;
  VolumeSerialNumber: DWORD;
  MaxComponentLen: DWORD;
  FileSystemFlags: DWORD;
begin
  if GetVolumeInformation(
       PChar(Drive),
       VolumeName,
       MAX_PATH,
       @VolumeSerialNumber,
       MaxComponentLen,
       FileSystemFlags,
       FileSystemName,
       MAX_PATH) then
  begin
    VolLabel := VolumeName;
    if VolLabel = '' then
      VolLabel := '(No Label)';

    FileSystem := FileSystemName;
    if FileSystem = '' then
      FileSystem := '(Unknown FS)';
  end
  else
  begin
    VolLabel := '(No Label)';
    FileSystem := '(Unknown FS)';
  end;
end;

procedure PrintDiskUsage(const Drive: string; DriveType: UINT);
var
  FreeAvailable, TotalBytes, FreeBytes: Int64;
  UsedBytes: Int64;
  PercentUsed: Double;
  TypeStr, VolLabel, FileSystem: string;
begin
  TypeStr := DriveTypeToStr(DriveType);
  GetVolumeInfo(Drive, VolLabel, FileSystem);

  if GetDiskFreeSpaceEx(PChar(Drive), FreeAvailable, TotalBytes, @FreeBytes) then
  begin
    UsedBytes := TotalBytes - FreeBytes;
    PercentUsed := (UsedBytes / TotalBytes) * 100;

    Writeln(Format('%-10s %-9s %-15s %-10s %10.2fG %10.2fG %10.2fG  %5.1f%%',
      [Drive,
       TypeStr,
       VolLabel,
       FileSystem,
       TotalBytes / 1e9,
       UsedBytes / 1e9,
       FreeBytes / 1e9,
       PercentUsed]));
  end
  else
    Writeln(Format('%-10s %-9s %-15s %-10s %s',
      [Drive, TypeStr, VolLabel, FileSystem, 'Unable to get disk info']));
end;

procedure RunDf;
var
  Drives: DWORD;
  I: Integer;
  DriveLetter: Char;
  DriveStr: string;
  DriveType: UINT;
begin
  Writeln('Filesystem  Type      Label           FS Type     Size (GB)   Used (GB)   Free (GB)  Used%');
  Writeln('-------------------------------------------------------------------------------------------');

  Drives := GetLogicalDrives;

  for I := 0 to 25 do
  begin
    if (Drives and (1 shl I)) <> 0 then
    begin
      DriveLetter := Char(Ord('A') + I);
      DriveStr := DriveLetter + ':\';

      DriveType := GetDriveType(PChar(DriveStr));

      if (DriveType = DRIVE_FIXED) or
         (DriveType = DRIVE_REMOVABLE) or
         (DriveType = DRIVE_REMOTE) then
      begin
        PrintDiskUsage(DriveStr, DriveType);
      end;
    end;
  end;
end;

begin
  try
    RunDf;
  except
    on E: Exception do
      Writeln('Error: ', E.Message);
  end;

  Writeln;
  Write('Press Enter to exit...');
  Readln;
end.

