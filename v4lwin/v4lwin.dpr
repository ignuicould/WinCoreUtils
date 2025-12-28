program v4lwin;

{$APPTYPE CONSOLE}

uses
  SysUtils, Windows, ActiveX, DirectShow9, Classes, Contnrs;

const
  IID_IPropertyBag: TGUID = '{55272A00-42CB-11CE-8135-00AA004BB851}';

type
  TFormatInfo = record
    Width: Integer;
    Height: Integer;
    BitCount: Integer;
    FrameRate: Double;
  end;
  PFormatInfo = ^TFormatInfo;

procedure ListVideoCaptureDevices;
var
  DevEnum: ICreateDevEnum;
  EnumMoniker: IEnumMoniker;
  Moniker: IMoniker;
  PropBag: IPropertyBag;
  Fetched: ULONG;
  Name: OleVariant;
  DeviceIndex: Integer;
  HR: HRESULT;
begin
  //CoInitialize(nil);
  try
    HR := CoCreateInstance(CLSID_SystemDeviceEnum, nil, CLSCTX_INPROC_SERVER,
                           IID_ICreateDevEnum, DevEnum);
    if Failed(HR) or (DevEnum = nil) then
    begin
      Writeln('Failed to create system device enumerator.');
      Exit;
    end;

    HR := DevEnum.CreateClassEnumerator(CLSID_VideoInputDeviceCategory, EnumMoniker, 0);
    if (HR <> S_OK) or (EnumMoniker = nil) then
    begin
      Writeln('No video capture devices found.');
      Exit;
    end;

    DeviceIndex := 0;
    while EnumMoniker.Next(1, Moniker, @Fetched) = S_OK do
    begin
      PropBag := nil;
      try
        HR := Moniker.BindToStorage(nil, nil, IID_IPropertyBag, PropBag);
        if Succeeded(HR) and Assigned(PropBag) then
        begin
          try
            Name := '';
            HR := PropBag.Read('FriendlyName', Name, nil);
            if Succeeded(HR) then
            begin
              Writeln(Format('Device %d: %s', [DeviceIndex, String(Name)]));
              Inc(DeviceIndex);
            end;
          except
            on E: Exception do
              Writeln('Exception during PropBag.Read: ', E.Message);
          end;
        end;
      except
        on E: Exception do
          Writeln('Exception during BindToStorage: ', E.Message);
      end;

      // Safely release PropBag and Moniker
      if Assigned(PropBag) then
      begin
        PropBag._Release;
        Pointer(PropBag) := nil;
      end;

      if Assigned(Moniker) then
      begin
        Moniker._Release;
        Pointer(Moniker) := nil;
      end;
    end;
  finally
    //CoUninitialize;
  end;
end;

procedure ListFormatsOfDevice(DeviceIndex: Integer);
var
  DevEnum: ICreateDevEnum;
  EnumMoniker: IEnumMoniker;
  Moniker: IMoniker;
  Fetched: ULONG;
  HR: HRESULT;
  Graph: IGraphBuilder;
  CaptureFilter: IBaseFilter;
  PinEnum: IEnumPins;
  Pin: IPin;
  VideoStreamConfig: IAMStreamConfig;
  Count, Size: Integer;
  i: Integer;
  Caps: TVideoStreamConfigCaps;
  pmt: PAMMediaType;
  VideoInfoHeader: PVideoInfoHeader;
  FrameWidth, FrameHeight: Integer;
  FrameRate: Double;
  CompressionStr: AnsiString;
  GroupedFormats: TStringList;
  FormatsList: TList;
  FormatInfo: PFormatInfo;
  j: Integer;
begin
  Graph := nil;
  CaptureFilter := nil;
  VideoStreamConfig := nil;

  HR := CoCreateInstance(CLSID_SystemDeviceEnum, nil, CLSCTX_INPROC_SERVER,
                         IID_ICreateDevEnum, DevEnum);
  if Failed(HR) or (DevEnum = nil) then
  begin
    Writeln('Failed to create system device enumerator.');
    Exit;
  end;

  HR := DevEnum.CreateClassEnumerator(CLSID_VideoInputDeviceCategory, EnumMoniker, 0);
  if (HR <> S_OK) or (EnumMoniker = nil) then
  begin
    Writeln('No video capture devices found.');
    Exit;
  end;

  i := 0;
  Moniker := nil;
  while EnumMoniker.Next(1, Moniker, @Fetched) = S_OK do
  begin
    if i = DeviceIndex then Break;
    Inc(i);
    Moniker := nil;
  end;

  if Moniker = nil then
  begin
    Writeln('Device index out of range.');
    Exit;
  end;

  HR := CoCreateInstance(CLSID_FilterGraph, nil, CLSCTX_INPROC_SERVER,
                         IID_IGraphBuilder, Graph);
  if Failed(HR) then
  begin
    Writeln('Failed to create filter graph.');
    Exit;
  end;

  HR := Moniker.BindToObject(nil, nil, IID_IBaseFilter, CaptureFilter);
  if Failed(HR) or (CaptureFilter = nil) then
  begin
    Writeln('Failed to bind moniker to filter object.');
    Exit;
  end;

  HR := Graph.AddFilter(CaptureFilter, 'Capture Filter');
  if Failed(HR) then
  begin
    Writeln('Failed to add capture filter to graph.');
    Exit;
  end;

  PinEnum := nil;
  HR := CaptureFilter.EnumPins(PinEnum);
  if Failed(HR) or (PinEnum = nil) then
  begin
    Writeln('Failed to enumerate pins.');
    Exit;
  end;

  VideoStreamConfig := nil;
  Pin := nil;
  while PinEnum.Next(1, Pin, nil) = S_OK do
  begin
    HR := Pin.QueryInterface(IID_IAMStreamConfig, VideoStreamConfig);
    if Succeeded(HR) and (VideoStreamConfig <> nil) then
      Break;
    Pin := nil;
  end;

  if VideoStreamConfig = nil then
  begin
    Writeln('No IAMStreamConfig interface found on device pins.');
    Exit;
  end;

  HR := VideoStreamConfig.GetNumberOfCapabilities(Count, Size);
  if Failed(HR) then
  begin
    Writeln('Failed to get number of capabilities.');
    Exit;
  end;

  if Size <> SizeOf(TVideoStreamConfigCaps) then
  begin
    Writeln('Unexpected TVideoStreamConfigCaps size.');
    Exit;
  end;

  GroupedFormats := TStringList.Create;
  GroupedFormats.Sorted := True;
  GroupedFormats.Duplicates := dupIgnore;

  for i := 0 to Count - 1 do
  begin
    pmt := nil;
    FillChar(Caps, SizeOf(Caps), 0);
    HR := VideoStreamConfig.GetStreamCaps(i, pmt, TVideoStreamConfigCaps(Caps));
    if Failed(HR) then
      Continue;

    if (pmt^.formattype = FORMAT_VideoInfo) and (pmt^.cbFormat >= SizeOf(TVideoInfoHeader)) then
    begin
      VideoInfoHeader := PVideoInfoHeader(pmt^.pbFormat);
      FrameWidth := VideoInfoHeader.bmiHeader.biWidth;
      FrameHeight := VideoInfoHeader.bmiHeader.biHeight;
      if VideoInfoHeader.AvgTimePerFrame > 0 then
        FrameRate := 10000000 / VideoInfoHeader.AvgTimePerFrame
      else
        FrameRate := 0;

      SetLength(CompressionStr, 4);
      CompressionStr[1] := AnsiChar(Byte(VideoInfoHeader.bmiHeader.biCompression));
      CompressionStr[2] := AnsiChar(Byte(VideoInfoHeader.bmiHeader.biCompression shr 8));
      CompressionStr[3] := AnsiChar(Byte(VideoInfoHeader.bmiHeader.biCompression shr 16));
      CompressionStr[4] := AnsiChar(Byte(VideoInfoHeader.bmiHeader.biCompression shr 24));

      j := GroupedFormats.IndexOf(string(CompressionStr));
      if j = -1 then
      begin
        FormatsList := TList.Create;
        GroupedFormats.AddObject(string(CompressionStr), FormatsList);
      end
      else
        FormatsList := TList(GroupedFormats.Objects[j]);

      New(FormatInfo);
      FormatInfo^.Width := FrameWidth;
      FormatInfo^.Height := FrameHeight;
      FormatInfo^.BitCount := VideoInfoHeader.bmiHeader.biBitCount;
      FormatInfo^.FrameRate := FrameRate;
      FormatsList.Add(FormatInfo);
    end;

    // Free memory
    if pmt^.cbFormat <> 0 then
      CoTaskMemFree(pmt^.pbFormat);
    if Assigned(pmt^.pUnk) then
      pmt^.pUnk._Release;
    CoTaskMemFree(pmt);
  end;

  // Output formatted list
  Writeln(Format('Supported formats for device %d:', [DeviceIndex]));
  for i := 0 to GroupedFormats.Count - 1 do
  begin
    Writeln(GroupedFormats[i], ':');
    FormatsList := TList(GroupedFormats.Objects[i]);
    for j := 0 to FormatsList.Count - 1 do
    begin
      FormatInfo := PFormatInfo(FormatsList[j]);
      Writeln(Format(' Size: %dx%d (%d bit) @ %.0fFPS',
        [FormatInfo^.Width, FormatInfo^.Height,
         FormatInfo^.BitCount, FormatInfo^.FrameRate]));
    end;
  end;

  // Cleanup
  for i := 0 to GroupedFormats.Count - 1 do
  begin
    FormatsList := TList(GroupedFormats.Objects[i]);
    for j := 0 to FormatsList.Count - 1 do
    begin
      Dispose(PFormatInfo(FormatsList[j]));
    end;
    FormatsList.Free;
  end;
  GroupedFormats.Free;
end;


var
  DeviceIndex: integer;
begin
  CoInitialize(nil);
  try
    if (ParamCount > 1) and (LowerCase(ParamStr(1)) = 'list-formats') then
    begin
      if TryStrToInt(ParamStr(2), DeviceIndex) then
        ListFormatsOfDevice(DeviceIndex)
      else
        Writeln('Invalid device index: ', ParamStr(2));
    end
    else if (ParamCount > 0) and (LowerCase(ParamStr(1)) = 'list-devices') then
      ListVideoCaptureDevices
    else
      Writeln('Usage:');
      Writeln('  v4lwin list-devices         List all video capture devices');
      Writeln('  v4lwin list-formats <n>     List supported formats for device <n>');
      //Exit;
  finally
    CoUninitialize;
  end;

  Write('Press ENTER to exit...');
  Readln;
end.
