program lspci;

{$APPTYPE CONSOLE}

uses
  System.SysUtils,
  System.Generics.Collections,
  System.StrUtils,
  System.Types,
  Winapi.ActiveX,
  ComObj,
  Variants;

// Define a record to hold the PCI device information
type
  TPciDevice = record
    Bus: Byte;
    Device: Byte;
    PciFunction: Byte;
    DeviceClass: string;
    VendorName: string;
    DeviceName: string;
    Revision: Byte;
    function ToString: string;
  end;

function TPciDevice.ToString: string;
begin
  Result := Format('%.2x:%.2x.%d %s: %s %s (rev %.2x)',
    [Bus, Device, PciFunction, DeviceClass, VendorName, DeviceName, Revision]);
end;

procedure ParsePciDeviceId(const DeviceID: string;
  out Bus: Byte; out Device: Byte; out PciFunction: Byte; out VendorID: Word; out DeviceIDNum: Word; out Revision: Byte);
var
  Parts, SubParts: TStringDynArray;
  ValueStr: string;
  I: Integer;
begin
  Bus := 0;
  Device := 0;
  PciFunction := 0;
  VendorID := 0;
  DeviceIDNum := 0;
  Revision := 0;

  Parts := DeviceID.Split(['\']);
  if Length(Parts) < 2 then Exit;

  SubParts := Parts[0].Split(['&']);
  for I := Low(SubParts) to High(SubParts) do
  begin
    ValueStr := SubParts[I];
    if StartsText('VEN_', ValueStr) then
      VendorID := StrToIntDef('$' + Copy(ValueStr, 5), 0)
    else if StartsText('DEV_', ValueStr) then
      DeviceIDNum := StrToIntDef('$' + Copy(ValueStr, 5), 0)
    else if StartsText('REV_', ValueStr) then
      Revision := StrToIntDef('$' + Copy(ValueStr, 5), 0);
  end;

  if Length(Parts) > 1 then
  begin
    SubParts := Parts[High(Parts)].Split(['&']);
    if Length(SubParts) >= 2 then
    begin
      try
        Bus := StrToIntDef('$' + SubParts[Length(SubParts)-2], 0);
        Device := StrToIntDef('$' + SubParts[Length(SubParts)-1], 0);
        PciFunction := 0;
      except
        // Leave as default
      end;
    end;
  end;
end;

var
  PciDevices: TList<TPciDevice>;
  WbemLocator: OleVariant;
  WbemServices: OleVariant;
  WbemObjectSet: OleVariant;
  WbemObject: OleVariant;
  Enum: IEnumVariant;
  TempDevice: TPciDevice;
  Hr: HResult;
  Fetched: LongWord;
  PnpDeviceID, PnpName, PnpDescription, PnpManufacturer: string;
  VendorIDNum, DeviceIDNum: Word;
  RevisionNum: Byte;
begin
  Hr := CoInitializeEx(nil, COINIT_APARTMENTTHREADED);
  if FAILED(Hr) then
  begin
    WriteLn('Failed to initialize COM library. Error: ' + IntToHex(Hr, 8));
    ReadLn;
    Exit;
  end;

  PciDevices := TList<TPciDevice>.Create;
  try
    WriteLn('Querying PCI devices via WMI (Windows)...');
    WriteLn('------------------------------------------');

    try
      WbemLocator := CreateOleObject('WbemScripting.SWbemLocator');
      WbemServices := WbemLocator.ConnectServer('.', 'root\cimv2');
      WbemObjectSet := WbemServices.ExecQuery('SELECT * FROM Win32_PnPEntity WHERE DeviceID LIKE ''PCI%''');

      Enum := IUnknown(WbemObjectSet._NewEnum) as IEnumVariant;
      if not Assigned(Enum) then
      begin
        WriteLn('Enumerator not available. No results or WMI problem.');
        Exit;
      end;

      while Enum.Next(1, WbemObject, Fetched) = S_OK do
      begin
        try
          if VarIsNull(WbemObject.DeviceID) then Continue;
          PnpDeviceID := WbemObject.DeviceID;

          if not VarIsNull(WbemObject.Name) then
            PnpName := WbemObject.Name
          else
            PnpName := '';

          if not VarIsNull(WbemObject.Description) then
            PnpDescription := WbemObject.Description
          else
            PnpDescription := '';

          if not VarIsNull(WbemObject.Manufacturer) then
            PnpManufacturer := WbemObject.Manufacturer
          else
            PnpManufacturer := '';

          ParsePciDeviceId(PnpDeviceID, TempDevice.Bus, TempDevice.Device, TempDevice.PciFunction,
                           VendorIDNum, DeviceIDNum, RevisionNum);

          TempDevice.DeviceClass := 'Unknown device';
          if PnpDescription <> '' then
            TempDevice.DeviceClass := PnpDescription
          else if PnpName <> '' then
            TempDevice.DeviceClass := PnpName;

          TempDevice.VendorName := PnpManufacturer;
          if TempDevice.VendorName = '' then TempDevice.VendorName := 'Unknown Vendor';

          TempDevice.DeviceName := PnpName;
          if TempDevice.DeviceName = '' then TempDevice.DeviceName := 'Unknown Device';

          TempDevice.Revision := RevisionNum;

          PciDevices.Add(TempDevice);
        except
          on E: Exception do
            WriteLn(Format('Error processing WMI object (DeviceID: %s): %s', [PnpDeviceID, E.Message]));
        end;
      end;

      for TempDevice in PciDevices do
        WriteLn(TempDevice.ToString);

    except
      on E: Exception do
        WriteLn('WMI access error: ' + E.Message);
    end;

    WriteLn('------------------------------------------');
    WriteLn('Press ENTER to exit...');
    ReadLn;

  finally
    PciDevices.Free;
    CoUninitialize;
  end;
end.

