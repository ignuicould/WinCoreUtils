program ddd;

{$APPTYPE CONSOLE}

uses
  System.SysUtils,
  System.Classes,
  Winapi.Windows,
  System.Math,
  System.StrUtils;

const
  IOCTL_DISK_GET_DRIVE_GEOMETRY = $00070000;
  IOCTL_STORAGE_GET_DEVICE_NUMBER = $002D1080;
  FSCTL_LOCK_VOLUME            = $00090018;
  FSCTL_DISMOUNT_VOLUME        = $00090020;
  FSCTL_ALLOW_EXTENDED_DASD_IO = $00090050;
  // Threshold for starting ETA calculation (100 MB)
  ETA_WARMUP_BYTES = 100 * 1024 * 1024;

type
  TMediaType = (
    Unknown, F5_1Pt2_512, F3_1Pt44_512, F3_2Pt88_512, F3_20Pt8_512,
    F3_720_512, F5_360_512, F5_320_512, F5_320_1024, F5_180_512,
    F5_160_512, RemovableMedia, FixedMedia, F3_120M_512, F3_640_512,
    F5_640_512, F3_1Pt2_512, F3_1Pt23_1024, F5_1Pt23_1024,
    F3_128Mb_512, F3_230Mb_512, F8_256_128, F3_200Mb_512, F3_240Mb_512,
    F3_32Mb_512
  );

  TDiskGeometry = record
    Cylinders: Int64;
    MediaType: TMediaType;
    TracksPerCylinder: DWORD;
    SectorsPerTrack: DWORD;
    BytesPerSector: DWORD;
  end;

  TStorageDeviceNumber = record
    DeviceType: DWORD;
    DeviceNumber: DWORD;
    PartitionNumber: DWORD;
  end;

  TStatusMode = (smNone, smProgress, smETA);

  TProgressInfo = record
    StartTime: TLargeInteger;
    Freq: TLargeInteger;
    TotalBytesToCopy: Int64;
    LastPrint: TLargeInteger;

    // Fields for ETA calculation (after 100MB warmup)
    ETACalcStartTime: TLargeInteger;
    ETACalcStartBytes: Int64;
    ETAInProgress: Boolean;
  end;

{ --- Drive Information Helpers --- }

function GetFileSizeEx64(Handle: THandle): Int64;
var
  FileSize: TLargeInteger;
begin
  if Winapi.Windows.GetFileSizeEx(Handle, FileSize) then
    Result := FileSize
  else
    Result := 0;
end;

function GetDiskSize(Handle: THandle): Int64;
var
  DiskGeometry: TDiskGeometry;
  BytesReturned: DWORD;
begin
  Result := 0;
  if DeviceIoControl(Handle, IOCTL_DISK_GET_DRIVE_GEOMETRY, nil, 0,
    @DiskGeometry, SizeOf(DiskGeometry), BytesReturned, nil) then
  begin
    Result := DiskGeometry.Cylinders * DiskGeometry.TracksPerCylinder *
              DiskGeometry.SectorsPerTrack * DiskGeometry.BytesPerSector;
  end;
end;

function GetPhysicalDriveNumber(const Path: string): Integer;
var
  Handle: THandle;
  sdn: TStorageDeviceNumber;
  BytesRet: DWORD;
begin
  Result := -1;
  Handle := CreateFile(PChar(Path), 0, FILE_SHARE_READ or FILE_SHARE_WRITE,
    nil, OPEN_EXISTING, 0, 0);
  if Handle <> INVALID_HANDLE_VALUE then
  begin
    if DeviceIoControl(Handle, IOCTL_STORAGE_GET_DEVICE_NUMBER, nil, 0, @sdn, SizeOf(sdn), BytesRet, nil) then
      Result := sdn.DeviceNumber;
    CloseHandle(Handle);
  end;
end;

procedure DismountVolumesOnPhysicalDrive(DriveNum: Integer);
var
  DriveMask: DWORD;
  I: Integer;
  DriveRoot: string;
  VolumePath: string;
  VolHandle: THandle;
  BytesRet: DWORD;
  sdn: TStorageDeviceNumber;
begin
  DriveMask := GetLogicalDrives;
  for I := 0 to 25 do
  begin
    if (DriveMask and (1 shl I)) <> 0 then
    begin
      DriveRoot := Char(Ord('A') + I) + ':';
      VolumePath := '\\.\' + DriveRoot;
      VolHandle := CreateFile(PChar(VolumePath), GENERIC_READ or GENERIC_WRITE,
        FILE_SHARE_READ or FILE_SHARE_WRITE, nil, OPEN_EXISTING, 0, 0);
      if VolHandle <> INVALID_HANDLE_VALUE then
      begin
        if DeviceIoControl(VolHandle, IOCTL_STORAGE_GET_DEVICE_NUMBER, nil, 0, @sdn, SizeOf(sdn), BytesRet, nil) then
        begin
          if Integer(sdn.DeviceNumber) = DriveNum then
          begin
            Writeln('Dismounting volume ' + DriveRoot + '...');
            DeviceIoControl(VolHandle, FSCTL_LOCK_VOLUME, nil, 0, nil, 0, BytesRet, nil);
            DeviceIoControl(VolHandle, FSCTL_DISMOUNT_VOLUME, nil, 0, nil, 0, BytesRet, nil);
          end;
        end;
        CloseHandle(VolHandle);
      end;
    end;
  end;
end;

procedure ListDrives;
var
  I: Integer;
  DevicePath: string;
  Handle: THandle;
  Size: Int64;
begin
  Writeln('Available Physical Drives:');
  Writeln('--------------------------------------------------');
  for I := 0 to 16 do
  begin
    DevicePath := Format('\\.\PhysicalDrive%d', [I]);
    Handle := CreateFile(PChar(DevicePath), 0, FILE_SHARE_READ or FILE_SHARE_WRITE,
      nil, OPEN_EXISTING, 0, 0);
    if Handle <> INVALID_HANDLE_VALUE then
    begin
      Size := GetDiskSize(Handle);
      if Size > 0 then
        Writeln(Format('%-20s Size: %10.2f GB', [DevicePath, Size / (1024*1024*1024)]));
      CloseHandle(Handle);
    end;
  end;
  Writeln('--------------------------------------------------');
end;

function ParseSize(const S: string): Int64;
var
  NumStr: string;
  Multiplier: Int64;
  Suffix: Char;
begin
  if S = '' then Exit(0);
  NumStr := S;
  Multiplier := 1;
  Suffix := UpCase(S[Length(S)]);
  if Suffix in ['K', 'M', 'G'] then
  begin
    NumStr := Copy(S, 1, Length(S) - 1);
    case Suffix of
      'K': Multiplier := 1024;
      'M': Multiplier := 1024 * 1024;
      'G': Multiplier := 1024 * 1024 * 1024;
    end;
  end;
  Result := StrToInt64Def(NumStr, 0) * Multiplier;
end;

function FormatDuration(Seconds: Double): string;
var
  H, M, S: Int64;
begin
  H := Trunc(Seconds / 3600);
  M := Trunc((Seconds - H * 3600) / 60);
  S := Round(Seconds - H * 3600 - M * 60);

  if H > 0 then
    Result := Format('%d:%s:%s', [H, IntToStr(M).PadLeft(2, '0'), IntToStr(S).PadLeft(2, '0')])
  else if M > 0 then
    Result := Format('%s:%s', [IntToStr(M).PadLeft(2, '0'), IntToStr(S).PadLeft(2, '0')])
  else
    Result := Format('00:%s', [IntToStr(S).PadLeft(2, '0')]);
end;

procedure UpdateProgress(var Info: TProgressInfo; CurrentBytes: Int64; Final: Boolean; StatusMode: TStatusMode);
var
  Now: TLargeInteger;
  Elapsed: Double;
  MBs: Double;
  Percent: Double;
  BarLen: Integer;
  Bar: string;
  RemainingBytes: Int64;
  EstimatedSeconds: Double;
  RemainingTimeStr: string;
  DisplayStr: string;
begin
  QueryPerformanceCounter(Now);

  // Only update console output periodically or on the final call
  if Final or (Now - Info.LastPrint > Info.Freq div 5) then
  begin

    // --- Common Calculations ---
    Elapsed := (Now - Info.StartTime) / Info.Freq;
    if Elapsed > 0 then
      MBs := (CurrentBytes / 1024 / 1024) / Elapsed
    else
      MBs := 0;

    // --- ETA Logic (StatusMode = smETA) ---
    if (StatusMode = smETA) and (Info.TotalBytesToCopy > 0) then
    begin
      // 1. Check for warmup completion (100MB)
      if (CurrentBytes >= ETA_WARMUP_BYTES) and (not Info.ETAInProgress) then
      begin
        Info.ETAInProgress := True;
        Info.ETACalcStartTime := Now;
        Info.ETACalcStartBytes := CurrentBytes;
      end;

      // 2. Calculate ETA if warmup is complete
      if Info.ETAInProgress then
      begin
        RemainingBytes := Info.TotalBytesToCopy - CurrentBytes;

        // Use time and bytes copied since the warmup started for a stable rate
        Elapsed := (Now - Info.ETACalcStartTime) / Info.Freq;

        // Bytes copied since ETA calculation started
        var CalibratedBytesCopied := CurrentBytes - Info.ETACalcStartBytes;

        if (Elapsed > 0) and (CalibratedBytesCopied > 0) then
        begin
          // Bytes per second (rate)
          var RateBPS := CalibratedBytesCopied / Elapsed;

          if RateBPS > 0 then
          begin
            EstimatedSeconds := RemainingBytes / RateBPS;
            RemainingTimeStr := FormatDuration(EstimatedSeconds);
          end
          else
            RemainingTimeStr := '---'; // Cannot estimate rate
        end
        else
          RemainingTimeStr := '... Warmup Rate ...'; // Should not happen often after warmup

        Percent := (CurrentBytes / Info.TotalBytesToCopy) * 100;
        if Percent > 100 then Percent := 100;

        DisplayStr := Format(#13'ETA: %s (%3.0f%%) @ %.2f MB/s', [
          RemainingTimeStr,
          Percent,
          MBs
        ]);
        Write(DisplayStr + StringOfChar(' ', 80 - Length(DisplayStr))); // Clear line
      end
      else
      begin
        // Display status during warmup
        DisplayStr := Format(#13'Warmup: %.2f MB of %.2f MB copied (%.2f MB/s)...', [
          CurrentBytes / (1024 * 1024),
          ETA_WARMUP_BYTES / (1024 * 1024),
          MBs
        ]);
        Write(DisplayStr + StringOfChar(' ', 80 - Length(DisplayStr))); // Clear line
      end;
    end
    // --- Progress Bar Logic (StatusMode = smProgress) ---
    else if StatusMode = smProgress then
    begin
      if Info.TotalBytesToCopy > 0 then
      begin
        Percent := (CurrentBytes / Info.TotalBytesToCopy) * 100;
        if Percent > 100 then Percent := 100;
        BarLen := Round(Percent / 5);
        if BarLen > 20 then BarLen := 20;
        Bar := StringOfChar('=', BarLen) + StringOfChar(' ', 20 - BarLen);
        Write(Format(#13'|%s| %3.0f%%  %.2f MB/s (%d bytes)', [Bar, Percent, MBs, CurrentBytes]));
      end
      else
        Write(Format(#13'Progress: %d bytes (%.2f MB) copied... %.2f MB/s    ', [CurrentBytes, CurrentBytes / (1024*1024), MBs]));
    end
    // --- No Progress Logic (StatusMode = smNone) ---
    else
    begin
        // Fallback for non-progress status, update only for very long runs
        if Final or (Now - Info.LastPrint > Info.Freq * 10) then // Update less frequently
            Write(Format(#13'%d bytes copied.', [CurrentBytes]));
    end;

    Info.LastPrint := Now;
    if Final then Writeln;
  end;
end;

procedure PrintUsage;
begin
  Writeln('Direct Disk Duplicator');
  Writeln('Usage: dd if=<src> of=<dst> [bs=size] [count=n] [skip=n] [seek=n] [status=mode] [conv=notrunc] [list=1]');
  Writeln('');
  Writeln('  if=PATH          Input file, \\.\PhysicalDriveN, "-" for stdin, or "zero" for null stream');
  Writeln('  of=PATH          Output file, \\.\PhysicalDriveN, or "-" for stdout');
  Writeln('  bs=SIZE          Block size (supports K, M, G). Must be multiple of 512 for physical drives.');
  Writeln('  count=N          Number of blocks to copy');
  Writeln('  skip=N           Skip N blocks in input');
  Writeln('  seek=N           Seek N blocks in output');
  Writeln('  status=progress  Show visual progress bar and speed (requires full size known)');
  Writeln('  status=eta       Show Estimated Time of Arrival (ETA) after 100MB warmup');
  Writeln('  conv=notrunc     Do not truncate output file');
  Writeln('  list=1           List available physical drives');
end;

label
  SuccessWrite;

var
  InputPath, OutputPath: string;
  BS: Int64 = 512;
  Count: Int64 = -1;
  Skip: Int64 = 0;
  Seek: Int64 = 0;
  StatusMode: TStatusMode = smNone;
  NoTrunc: Boolean = False;
  ShouldDelayBootBlock: Boolean = False;
  BSBuffer: Pointer = nil;
  InHandle, OutHandle: THandle;
  Buffer: Pointer;
  BytesRead, BytesWritten: DWORD;
  TotalCopied: Int64 = 0;
  BlocksRead: Int64 = 0;
  BlocksWritten: Int64 = 0;
  I: Integer;
  Arg: string;
  ProgInfo: TProgressInfo;
  liDistance: TLargeInteger;
  DetectedInputSize: Int64;
  CreationDisp: DWORD;
  FlagsAndAttrs: DWORD;
  BytesRet: DWORD;
  TargetDriveNum: Integer;
  UseZeroStream: Boolean = False;
  RetryCount: Integer;

begin
  try
    if ParamCount = 0 then begin PrintUsage; Exit; end;

    for I := 1 to ParamCount do
    begin
      Arg := ParamStr(I);
      if StartsText('if=', Arg) then InputPath := Copy(Arg, 4, MaxInt)
      else if StartsText('of=', Arg) then OutputPath := Copy(Arg, 4, MaxInt)
      else if StartsText('bs=', Arg) then BS := ParseSize(Copy(Arg, 4, MaxInt))
      else if StartsText('count=', Arg) then Count := StrToInt64Def(Copy(Arg, 7, MaxInt), -1)
      else if StartsText('skip=', Arg) then Skip := StrToInt64Def(Copy(Arg, 6, MaxInt), 0)
      else if StartsText('seek=', Arg) then Seek := StrToInt64Def(Copy(Arg, 6, MaxInt), 0)
      else if SameText(Arg, 'status=progress') then StatusMode := smProgress
      else if SameText(Arg, 'status=eta') then StatusMode := smETA
      else if SameText(Arg, 'conv=notrunc') then NoTrunc := True
      else if SameText(Arg, 'list=1') then begin ListDrives; Exit; end;
    end;

    if (InputPath = '') or (OutputPath = '') then begin Writeln('Error: "if" and "of" parameters required.'); Exit; end;

    // Handle Input
    if SameText(InputPath, 'zero') then
    begin
      UseZeroStream := True;
      InHandle := INVALID_HANDLE_VALUE;
    end
    else if InputPath = '-' then
      InHandle := GetStdHandle(STD_INPUT_HANDLE)
    else
    begin
      InHandle := CreateFile(PChar(InputPath), GENERIC_READ, FILE_SHARE_READ or FILE_SHARE_WRITE,
        nil, OPEN_EXISTING, FILE_FLAG_SEQUENTIAL_SCAN, 0);
      if InHandle = INVALID_HANDLE_VALUE then
        raise Exception.Create('Cannot open input: ' + SysErrorMessage(GetLastError));
    end;

    // Handle Output
    if OutputPath = '-' then
      OutHandle := GetStdHandle(STD_OUTPUT_HANDLE)
    else
    begin
      FlagsAndAttrs := FILE_ATTRIBUTE_NORMAL;
      if StartsText('\\.\PhysicalDrive', OutputPath) then
      begin
        TargetDriveNum := GetPhysicalDriveNumber(OutputPath);
        if TargetDriveNum <> -1 then DismountVolumesOnPhysicalDrive(TargetDriveNum);
        CreationDisp := OPEN_EXISTING;

        if (BS mod 512 <> 0) then
          Writeln('Warning: Block size is not a multiple of 512. Direct I/O might fail.');

        // Use NO_BUFFERING/WRITE_THROUGH only for physical drives for best performance
        FlagsAndAttrs := FILE_FLAG_NO_BUFFERING or FILE_FLAG_WRITE_THROUGH;
      end
      else if NoTrunc then CreationDisp := OPEN_ALWAYS
      else CreationDisp := CREATE_ALWAYS;

      // Need GENERIC_READ for the final Boot Block write step to work if ReadFile is needed for seeking
      OutHandle := CreateFile(PChar(OutputPath), GENERIC_WRITE or GENERIC_READ,
        FILE_SHARE_READ or FILE_SHARE_WRITE, nil, CreationDisp, FlagsAndAttrs, 0);
    end;

    if OutHandle = INVALID_HANDLE_VALUE then
      raise Exception.Create('Cannot open output: ' + SysErrorMessage(GetLastError));

    if StartsText('\\.\PhysicalDrive', OutputPath) then
    begin
      DeviceIoControl(OutHandle, FSCTL_ALLOW_EXTENDED_DASD_IO, nil, 0, nil, 0, BytesRet, nil);
      DeviceIoControl(OutHandle, FSCTL_LOCK_VOLUME, nil, 0, nil, 0, BytesRet, nil);
      DeviceIoControl(OutHandle, FSCTL_DISMOUNT_VOLUME, nil, 0, nil, 0, BytesRet, nil);
    end;

    // --- Default Boot Block Delay Logic ---
    // If writing to a Physical Drive and not using 'zero' or stdin, enable delay.
    ShouldDelayBootBlock := StartsText('\\.\PhysicalDrive', OutputPath) and
                            (not UseZeroStream) and
                            (InputPath <> '-');

    // Perform Boot Block Read/Skip Logic
    if ShouldDelayBootBlock then
    begin
      //Writeln(Format('Mode: Delayed Boot Block write enabled (Default for Physical Drives). Reading first block (%s bytes)...', [IntToStr(BS)]));

      // The size of the block to skip is BS
      var BootBlockSkipSize := BS;

      BSBuffer := VirtualAlloc(nil, BootBlockSkipSize, MEM_COMMIT or MEM_RESERVE, PAGE_READWRITE);
      if BSBuffer = nil then raise Exception.Create('Failed to allocate Boot Block buffer.');

      // Read the first block (size BS) from the start of the input
      SetFilePointerEx(InHandle, 0, nil, FILE_BEGIN);
      if not ReadFile(InHandle, BSBuffer^, BootBlockSkipSize, BytesRead, nil) then
        raise Exception.Create('Failed to read Boot Block from input: ' + SysErrorMessage(GetLastError));
      if BytesRead <> BootBlockSkipSize then
        raise Exception.Create(Format('Input file too small to contain a %s-byte Boot Block.', [IntToStr(BootBlockSkipSize)]));

      // Rewind input handle past the first block (the next read will skip the BS)
      liDistance := BootBlockSkipSize;
      SetFilePointerEx(InHandle, liDistance, nil, FILE_BEGIN);

      // Reset TotalCopied for the main loop
      TotalCopied := 0;
    end;

    try
      ProgInfo.TotalBytesToCopy := 0;
      // Status mode requires total bytes to be known
      if StatusMode in [smProgress, smETA] then
      begin
        if Count > 0 then
          ProgInfo.TotalBytesToCopy := Count * BS
        else if UseZeroStream then
        begin
          if StartsText('\\.\PhysicalDrive', OutputPath) then
            ProgInfo.TotalBytesToCopy := GetDiskSize(OutHandle) - (Seek * BS);
        end
        else if InputPath <> '-' then
        begin
          if StartsText('\\.\PhysicalDrive', InputPath) then
            DetectedInputSize := GetDiskSize(InHandle)
          else
            DetectedInputSize := GetFileSizeEx64(InHandle);

          if DetectedInputSize > 0 then
            // If ShouldDelayBootBlock is true, subtract one block size (BS) from the total size calculation
            ProgInfo.TotalBytesToCopy := DetectedInputSize - (Skip * BS) - IfThen(ShouldDelayBootBlock, BS, 0);
        end;

        // If TotalBytesToCopy is 0, we can't show progress/ETA, revert to none
        if ProgInfo.TotalBytesToCopy <= 0 then StatusMode := smNone;
      end;

      // Initialize ETA calculation state
      ProgInfo.ETACalcStartTime := 0;
      ProgInfo.ETACalcStartBytes := 0;
      ProgInfo.ETAInProgress := False;

      // Set file pointers for actual data copy start
      if (not UseZeroStream) and (Skip > 0) then
      begin
        liDistance := Skip * BS;
        SetFilePointerEx(InHandle, liDistance, nil, FILE_BEGIN);
      end;

      // If we are delaying Boot Block write, we seek past one block (BS bytes) on the output first (only if no user seek).
      if ShouldDelayBootBlock and (Seek = 0) then
      begin
        liDistance := BS; // Skip the first block (size BS) on output
        SetFilePointerEx(OutHandle, liDistance, nil, FILE_BEGIN);
      end
      else if Seek > 0 then
      begin
        liDistance := Seek * BS;
        SetFilePointerEx(OutHandle, liDistance, nil, FILE_BEGIN);
      end;

      Buffer := VirtualAlloc(nil, BS, MEM_COMMIT or MEM_RESERVE, PAGE_READWRITE);
      if Buffer = nil then raise Exception.Create('Failed to allocate aligned buffer.');

      QueryPerformanceFrequency(ProgInfo.Freq);
      QueryPerformanceCounter(ProgInfo.StartTime);
      ProgInfo.LastPrint := 0;

      try
        while (Count = -1) or (BlocksRead < Count) do
        begin
          if UseZeroStream then
          begin
            FillChar(Buffer^, BS, 0);
            BytesRead := BS;
          end
          else
          begin
            if not ReadFile(InHandle, Buffer^, BS, BytesRead, nil) then Break;
            if BytesRead = 0 then Break;
          end;

          Inc(BlocksRead);

          if not WriteFile(OutHandle, Buffer^, BytesRead, BytesWritten, nil) then
          begin
            // Check if device node flickered (common on dismount or sector 0 writes)
            if ((GetLastError = ERROR_NOT_READY) or (GetLastError = ERROR_BAD_UNIT) or (GetLastError = ERROR_DEV_NOT_EXIST))
               and StartsText('\\.\PhysicalDrive', OutputPath) then
            begin
                CloseHandle(OutHandle);
                OutHandle := INVALID_HANDLE_VALUE;

                // Retry loop to re-acquire the device handle
                for RetryCount := 1 to 10 do
                begin
                   Sleep(200 * RetryCount); // Incremental backoff
                   OutHandle := CreateFile(PChar(OutputPath), GENERIC_WRITE or GENERIC_READ,
                      FILE_SHARE_READ or FILE_SHARE_WRITE, nil, OPEN_EXISTING, FlagsAndAttrs, 0);

                   if OutHandle <> INVALID_HANDLE_VALUE then
                   begin
                      // Re-establish control
                      DeviceIoControl(OutHandle, FSCTL_ALLOW_EXTENDED_DASD_IO, nil, 0, nil, 0, BytesRet, nil);
                      DeviceIoControl(OutHandle, FSCTL_LOCK_VOLUME, nil, 0, nil, 0, BytesRet, nil);
                      DeviceIoControl(OutHandle, FSCTL_DISMOUNT_VOLUME, nil, 0, nil, 0, BytesRet, nil);

                      // Calculate current absolute position on the physical drive
                      liDistance := TotalCopied; // Total bytes written in the loop (relative to start of copy)

                      // Account for the initial seek/skip done before the loop started.
                      if ShouldDelayBootBlock and (Seek = 0) then
                      begin
                          // Initial start was at BS, so add that offset to get the absolute position.
                          liDistance := liDistance + BS;
                      end
                      else if Seek > 0 then
                      begin
                          // Initial start was at Seek * BS, so add that offset.
                          liDistance := liDistance + (Seek * BS);
                      end;

                      // liDistance now holds the absolute byte offset for the next write.
                      SetFilePointerEx(OutHandle, liDistance, nil, FILE_BEGIN);

                      // Try writing the failed block again
                      if WriteFile(OutHandle, Buffer^, BytesRead, BytesWritten, nil) then
                         goto SuccessWrite;
                   end;
                end;
            end;
            raise Exception.Create('Write error: ' + SysErrorMessage(GetLastError));
          end;

          SuccessWrite:
          Inc(TotalCopied, BytesWritten);
          Inc(BlocksWritten);

          if StatusMode <> smNone then UpdateProgress(ProgInfo, TotalCopied, False, StatusMode);

          // Check if we hit the limit when using 'zero' stream
          if UseZeroStream and (Count = -1) and (ProgInfo.TotalBytesToCopy > 0) and (TotalCopied >= ProgInfo.TotalBytesToCopy) then
            Break;
        end;
        if StatusMode <> smNone then UpdateProgress(ProgInfo, TotalCopied, True, StatusMode);

        // Final Boot Block Write Step
        if ShouldDelayBootBlock and (BSBuffer <> nil) and (OutputPath <> '-') then
        begin
          //Writeln(Format('Writing delayed Boot Block (%s bytes) back to sector 0...', [IntToStr(BS)]));

          // The size of the block to write back is BS
          var BootBlockSkipSize := BS;

          // Seek back to the start (absolute position 0)
          SetFilePointerEx(OutHandle, 0, nil, FILE_BEGIN);

          // Write the stored Boot Block/GPT data (size BS)
          if not WriteFile(OutHandle, BSBuffer^, BootBlockSkipSize, BytesWritten, nil) then
            Writeln('Warning: Failed to write Boot Block back to sector 0: ' + SysErrorMessage(GetLastError))
          else
            Writeln('Boot Sector successfully written.');
        end;

        Writeln(Format('%d+0 records in', [BlocksRead]));
        Writeln(Format('%d+0 records out', [BlocksWritten]));
        Writeln(Format('%d bytes copied.', [TotalCopied]));
      finally
        VirtualFree(Buffer, 0, MEM_RELEASE);
        // Free Boot Block buffer if allocated
        if BSBuffer <> nil then VirtualFree(BSBuffer, 0, MEM_RELEASE);
      end;
    finally
      if (InHandle <> INVALID_HANDLE_VALUE) then CloseHandle(InHandle);
      // Close output handle if it's not stdout, as stdout is handled by the console manager
      if (OutHandle <> INVALID_HANDLE_VALUE) and (OutputPath <> '-') then CloseHandle(OutHandle);
    end;
  except
    on E: Exception do Writeln('Error: ' + E.Message);
  end;
  Write('Press Enter to close...');
  Readln;
end.
