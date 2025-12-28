program lss;

{$APPTYPE CONSOLE}

uses
  System.SysUtils,
  Windows;

procedure ListDirectory(const Path: string; ShowHidden: Boolean; LongFormat: Boolean);
var
  FindData: TWin32FindData;
  SearchHandle: THandle;
  FileName, AttrStr, SizeStr, TimeStr: string;
  FileAttr: DWORD;
  FileTime, LocalFileTime: TFileTime;
  SysTime: TSystemTime;
  FileDateTime: TDateTime;
  FileSize: Int64;
begin
  SearchHandle := FindFirstFile(PChar(IncludeTrailingPathDelimiter(Path) + '*'), FindData);
  if SearchHandle = INVALID_HANDLE_VALUE then
  begin
    Writeln('Directory not found or empty.');
    Exit;
  end;

  if LongFormat then
  begin
    Writeln('Attr           Size  Modified             Name');
    Writeln('--------------------------------------------------------');
  end;

  repeat
    FileName := FindData.cFileName;
    FileAttr := FindData.dwFileAttributes;

    // Skip '.' and '..'
    if (FileName = '.') or (FileName = '..') then
      Continue;

    // Skip hidden/system unless -a
    if not ShowHidden then
      if (FileAttr and (FILE_ATTRIBUTE_HIDDEN or FILE_ATTRIBUTE_SYSTEM)) <> 0 then
        Continue;

    if LongFormat then
    begin
      // Build attribute string
      AttrStr := '';
      if (FileAttr and FILE_ATTRIBUTE_DIRECTORY) <> 0 then AttrStr := AttrStr + 'd' else AttrStr := AttrStr + '-';
      if (FileAttr and FILE_ATTRIBUTE_READONLY) <> 0 then AttrStr := AttrStr + 'r' else AttrStr := AttrStr + '-';
      if (FileAttr and FILE_ATTRIBUTE_HIDDEN) <> 0 then AttrStr := AttrStr + 'h' else AttrStr := AttrStr + '-';
      if (FileAttr and FILE_ATTRIBUTE_SYSTEM) <> 0 then AttrStr := AttrStr + 's' else AttrStr := AttrStr + '-';
      if (FileAttr and FILE_ATTRIBUTE_ARCHIVE) <> 0 then AttrStr := AttrStr + 'a' else AttrStr := AttrStr + '-';

      // File size
      FileSize := Int64(FindData.nFileSizeHigh) shl 32 + FindData.nFileSizeLow;
      SizeStr := FormatFloat('#,##0', FileSize);

      // Modified time
      FileTime := FindData.ftLastWriteTime;
      FileTimeToLocalFileTime(FileTime, LocalFileTime);
      FileTimeToSystemTime(LocalFileTime, SysTime);
      FileDateTime := SystemTimeToDateTime(SysTime);
      TimeStr := FormatDateTime('yyyy-mm-dd hh:nn:ss', FileDateTime);

      // Output
      Writeln(Format('%-5s  %12s  %-19s  %s',
        [AttrStr, SizeStr, TimeStr, FileName]));
    end
    else
      Writeln(FileName);

  until not FindNextFile(SearchHandle, FindData);

  Windows.FindClose(SearchHandle);
end;

var
  ShowHidden, LongFormat: Boolean;
  Path, arg: string;
  i: Integer;
begin
  ShowHidden := False;
  LongFormat := False;
  Path := '.';

  // Argument parsing
  for i := 1 to ParamCount do
  begin
    arg := LowerCase(ParamStr(i));
    if arg = '-a' then
      ShowHidden := True
    else if arg = '-l' then
      LongFormat := True
    else if (arg = '-la') or (arg = '-al') then
    begin
      LongFormat := True;
      ShowHidden := True;
    end
    else if (arg[1] <> '-') then
      Path := arg;
  end;

  ListDirectory(Path, ShowHidden, LongFormat);

  Write('Press Enter to exit...');
  Readln;
end.

