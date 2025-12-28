program lsusb;

{$APPTYPE CONSOLE}

{$R *.res}

uses
  System.SysUtils, ActiveX, ComObj, Variants, Classes, RegularExpressions, System.Generics.Collections;

// Global constants for Class GUIDs (optional, but good for readability)
const
  GUID_CAMERA: string = '{ca3e7ab9-b4c3-4ae6-8251-579ef933890f}';
  GUID_IMAGE: string  = '{6bdd1fc6-810f-11d0-bec7-08002be2092f}';
  GUID_MEDIA: string  = '{4d36e96c-e325-11ce-bfc1-08002be10318}'; // Multimedia devices, might include video capture cards

// Helper function to check if a string is a valid hexadecimal representation
// (A simplified version since TryStrToHex is not directly available)
function IsHex(const S: string): Boolean;
var
  I: Integer;
begin
  Result := (Length(S) > 0); // Must not be empty
  if Result then
  begin
    for I := 1 to Length(S) do
    begin
      if not (CharInSet(S[I], ['0'..'9', 'A'..'F', 'a'..'f'])) then
      begin
        Result := False;
        Break;
      end;
    end;
  end;
end;

// Procedure to list currently connected USB devices with detailed info,
// specifically identifying video input devices.
procedure ListVideoUSBDevices;
var
  WMIServices: OLEVariant;
  WMIObjectSet: OLEVariant;
  WMIObject: OLEVariant;
  Enum: IEnumVariant;
  Value: Cardinal;
  PropValue: OLEVariant;
  PropertyNames: TStringList;
  I: Integer;
  DeviceClassGuid: string;
  DeviceName: string;
  DeviceDescription: string;
  IsVideoInputDevice: Boolean;
begin
  CoInitialize(nil); // Initialize COM library for the current thread
  try // Outer try for CoInitialize/CoUninitialize
    WriteLn('Connecting to WMI...');
    try // Try for WMI connection and query
      WMIServices := CreateOleObject('WbemScripting.SWbemLocator');
      WMIObjectSet := WMIServices.ConnectServer('localhost', 'root\CIMV2').ExecQuery(
        'SELECT * FROM Win32_PnPEntity WHERE PNPDeviceID LIKE "USB\\%" AND ConfigManagerErrorCode = 0');
    except
      on E: Exception do
      begin
        Writeln('Error during WMI connection or query: ', E.Message);
        Exit; // Exit if initial connection/query fails
      end;
    end;

    WriteLn('Query executed. Enumerating currently connected USB devices...');

    Enum := IUnknown(WMIObjectSet._NewEnum) as IEnumVariant; // Get the enumerator

    PropertyNames := TStringList.Create;
    try // Try for PropertyNames TStringList creation and freeing
      PropertyNames.Add('Name');
      PropertyNames.Add('DeviceID');
      PropertyNames.Add('Caption');
      PropertyNames.Add('Description');
      PropertyNames.Add('Manufacturer');
      PropertyNames.Add('Service');
      PropertyNames.Add('ClassGuid');
      PropertyNames.Add('HardwareID');
      PropertyNames.Add('CompatibleID');
      PropertyNames.Add('ConfigManagerErrorCode');
      PropertyNames.Add('Present');
      PropertyNames.Add('Status');
      PropertyNames.Add('StatusInfo');
      PropertyNames.Add('Availability');

      try // New: Try block specifically for the enumeration loop and its cleanup
        while Enum.Next(1, WMIObject, Value) = 0 do // Loop through each WMI object
        begin
          //Writeln('--- Device Found ---');
          DeviceClassGuid := '';
          DeviceName := '';
          DeviceDescription := '';
          IsVideoInputDevice := False;

          try // Try block for processing each individual device
            // Retrieve ClassGuid, Name, and Description first
            PropValue := WMIObject.Properties_.Item('ClassGuid');
            if not VarIsNull(PropValue.Value) then
              DeviceClassGuid := Uppercase(VarToStr(PropValue.Value));

            PropValue := WMIObject.Properties_.Item('Name');
            if not VarIsNull(PropValue.Value) then
              DeviceName := Uppercase(VarToStr(PropValue.Value));

            PropValue := WMIObject.Properties_.Item('Description');
            if not VarIsNull(PropValue.Value) then
              DeviceDescription := Uppercase(VarToStr(PropValue.Value));

            // Primary identification: ClassGuid check
            if (DeviceClassGuid = GUID_CAMERA) or
               (DeviceClassGuid = GUID_IMAGE) or
               (DeviceClassGuid = GUID_MEDIA) then
            begin
              IsVideoInputDevice := True;
            end;

            // Secondary identification: Heuristic keyword check
            if not IsVideoInputDevice then
            begin
              if (Pos('CAMERA', DeviceName) > 0) or
                 (Pos('WEBCAM', DeviceName) > 0) or
                 (Pos('VIDEO', DeviceName) > 0) or
                 (Pos('CAPTURE', DeviceName) > 0) or
                 (Pos('STREAM', DeviceName) > 0) or
                 (Pos('CAMERA', DeviceDescription) > 0) or
                 (Pos('WEBCAM', DeviceDescription) > 0) or
                 (Pos('VIDEO', DeviceDescription) > 0) or
                 (Pos('CAPTURE', DeviceDescription) > 0) or
                 (Pos('STREAM', DeviceDescription) > 0) then
              begin
                IsVideoInputDevice := True;
              end;
            end;

            if IsVideoInputDevice then
            begin
              Writeln('!!! THIS IS LIKELY A VIDEO INPUT DEVICE (Webcam/Capture Card) !!!');
            end else begin
              WMIObject := Unassigned;
              Continue;
            end;

            // Display all properties
            for I := 0 to PropertyNames.Count - 1 do
            begin
              try // Try block for retrieving each property
                PropValue := WMIObject.Properties_.Item(PropertyNames[I]);

                if not VarIsNull(PropValue.Value) then
                begin
                  if VarIsArray(PropValue.Value) then
                  begin
                    Writeln(PropertyNames[I], ':');
                    for Value := VarArrayLowBound(PropValue.Value, 1) to VarArrayHighBound(PropValue.Value, 1) do
                    begin
                      Writeln('  - ', VarToStr(PropValue.Value[Value]));
                    end;
                  end
                  else
                  begin
                    Writeln(PropertyNames[I], ': ', VarToStr(PropValue.Value));
                  end;
                end
                else
                begin
                  Writeln(PropertyNames[I], ': <Not Available>');
                end;
              except
                on E: Exception do
                  Writeln('Error retrieving property "', PropertyNames[I], '": ', E.Message);
              end;
            end; // for I

            Writeln('--------------------------------------');
          except
            on E: Exception do // Catch errors during individual device processing
            begin
              Writeln('Error processing WMI object: ', E.Message);
              try
                Writeln('WMI Object Path: ', WMIObject.Path_.Path);
              except
                on E2: Exception do
                  Writeln('Could not retrieve WMI Object Path: ', E2.Message);
              end;
              Writeln('--------------------------------------');
            end;
          end;
          WMIObject := Unassigned; // Explicitly clear OLEVariant for current object
        end; // while Enum.Next
        WriteLn('Finished enumerating devices.');
      except
        on E: Exception do // New: Catch exceptions during the main enumeration loop itself
          Writeln('Error during device enumeration: ', E.Message);
      end; // End of new try block for enumeration

    finally // Finally for PropertyNames TStringList
      Enum := nil; // Release the enumerator interface
      WMIObjectSet := Unassigned; // Clear the result set OLEVariant
      WMIServices := Unassigned;   // Clear the locator OLEVariant
      PropertyNames.Free; // Free the TStringList
    end;
  finally // Finally for CoInitialize/CoUninitialize
    // New: Wrap CoUninitialize in its own try..except block
//    try
//      CoUninitialize;
//    except
//      on E: Exception do
//        Writeln('Error during CoUninitialize: ', E.Message);
//    end;
  end;
end;

// Procedure to list currently connected USB devices with detailed info
procedure ListConnectedUSBDevices;
var
  WMIServices: OLEVariant;
  WMIObjectSet: OLEVariant;
  WMIObject: OLEVariant;
  Enum: IEnumVariant;
  Value: Cardinal;
  PropValue: OLEVariant; // General purpose OLEVariant for property values
  PropertyNames: TStringList; // To store a list of properties we want to display
  I: Integer;
begin
  CoInitialize(nil); // Initialize COM library for the current thread
  try
    WriteLn('Connecting to WMI...');
    try
      WMIServices := CreateOleObject('WbemScripting.SWbemLocator');
      WMIObjectSet := WMIServices.ConnectServer('localhost', 'root\CIMV2').ExecQuery(
        'SELECT * FROM Win32_PnPEntity WHERE PNPDeviceID LIKE "USB\\%" AND ConfigManagerErrorCode = 0');
        // Using SELECT * to get all properties, then filtering which ones to display
        // This is often simpler than explicitly listing every property in SELECT
    except
      on E: Exception do
      begin
        Writeln('Error during WMI connection or query: ', E.Message);
        Exit; // Exit if initial connection/query fails
      end;
    end;

    WriteLn('Query executed. Enumerating currently connected USB devices...');

    Enum := IUnknown(WMIObjectSet._NewEnum) as IEnumVariant; // Get the enumerator for the result set

    // Define the list of properties we want to display.
    // Order matters for display, but not for retrieval.
    PropertyNames := TStringList.Create;
    try
      PropertyNames.Add('Name');
      PropertyNames.Add('DeviceID');
      PropertyNames.Add('Caption');
      PropertyNames.Add('Description');
      PropertyNames.Add('Manufacturer');
      PropertyNames.Add('Service');
      PropertyNames.Add('ClassGuid');
      PropertyNames.Add('HardwareID'); // This is often an array, we'll handle it
      PropertyNames.Add('CompatibleID'); // This is often an array, we'll handle it
      PropertyNames.Add('ConfigManagerErrorCode'); // Should always be 0, but good for verification
      PropertyNames.Add('Present');
      PropertyNames.Add('Status');
      PropertyNames.Add('StatusInfo');
      PropertyNames.Add('Availability');
      // Add other properties if needed: InstallDate, LastErrorCode, PowerManagementSupported, etc.

      while Enum.Next(1, WMIObject, Value) = 0 do // Loop through each WMI object
      begin
        try
          Writeln('--- Device Found ---');
          // Iterate through our desired properties and display them
          for I := 0 to PropertyNames.Count - 1 do
          begin
            try
              PropValue := WMIObject.Properties_.Item(PropertyNames[I]);

              // Check if the property exists and has a value
              if not VarIsNull(PropValue.Value) then
              begin
                if VarIsArray(PropValue.Value) then // Handle array properties like HardwareID
                begin
                  Writeln(PropertyNames[I], ':');
                  for Value := VarArrayLowBound(PropValue.Value, 1) to VarArrayHighBound(PropValue.Value, 1) do
                  begin
                    Writeln('  - ', VarToStr(PropValue.Value[Value]));
                  end;
                end
                else
                begin
                  Writeln(PropertyNames[I], ': ', VarToStr(PropValue.Value));
                end;
              end
              else
              begin
                Writeln(PropertyNames[I], ': <Not Available>');
              end;
            except
              on E: Exception do
                Writeln('Error retrieving property "', PropertyNames[I], '": ', E.Message);
            end;
          end; // for I

          Writeln('--------------------------------------');
        except
          on E: Exception do
          begin
            Writeln('Error processing WMI object: ', E.Message);
            try
              Writeln('WMI Object Path: ', WMIObject.Path_.Path); // Try to get the path
            except
              on E2: Exception do
                Writeln('Could not retrieve WMI Object Path: ', E2.Message);
            end;
            Writeln('--------------------------------------');
          end;
        end;
        WMIObject := Unassigned; // Explicitly clear the OLEVariant for the current object
      end; // while Enum.Next
      WriteLn('Finished enumerating devices.');
    finally
      Enum := nil; // Release the enumerator interface
      WMIObjectSet := Unassigned; // Clear the result set OLEVariant
      WMIServices := Unassigned;   // Clear the locator OLEVariant
    end;
  finally
    PropertyNames.Free; // Free the TStringList
    CoUninitialize;     // Uninitialize COM library
  end;
end;

// Function to extract VID and PID from PNPDeviceID string
function ExtractVidPid(const DeviceID: string): TPair<string, string>;
var
  VidPos, PidPos: Integer;
  VidStr, PidStr: string;
begin
  Result.Key := '0000'; // Default VID
  Result.Value := '0000'; // Default PID

  VidPos := Pos('VID_', Uppercase(DeviceID));
  if VidPos > 0 then
  begin
    VidPos := VidPos + Length('VID_');
    VidStr := Copy(DeviceID, VidPos, 4);
    if IsHex(VidStr) then // <--- Corrected to use IsHex
      Result.Key := Lowercase(VidStr);
  end;

  PidPos := Pos('PID_', Uppercase(DeviceID));
  if PidPos > 0 then
  begin
    PidPos := PidPos + Length('PID_');
    PidStr := Copy(DeviceID, PidPos, 4);
    if IsHex(PidStr) then // <--- Corrected to use IsHex
      Result.Value := Lowercase(PidStr);
  end;
end;

// Function to get Bus and Device Number
// This is an oversimplification for a true "Bus 001 Device 003" mapping,
// as Windows USB topology is different. We'll use a simple index per controller/hub if possible.
// For now, let's just use a counter for "Bus" and "Device".
function GetBusAndDeviceNumber(var BusCounter, DeviceCounter: Integer): TPair<string, string>;
begin
  Inc(DeviceCounter);
  // Reset device counter and increment bus if a certain number of devices reached
  // This is an arbitrary way to simulate multiple buses for demonstration
  if DeviceCounter > 255 then // Arbitrary reset for demo purposes
  begin
    Inc(BusCounter);
    DeviceCounter := 1;
  end;

  Result.Key := Format('%.3d', [BusCounter]);
  Result.Value := Format('%.3d', [DeviceCounter]);
end;


procedure ListUSBDevices;
var
  WMIServices: OLEVariant;
  WMIObjectSet: OLEVariant;
  WMIObject: OLEVariant;
  Enum: IEnumVariant;
  Value: Cardinal; // <--- The variable to receive the count
  PropValue: OLEVariant;
  PnPDeviceIDStr: string;
  ManufacturerStr: string;
  CaptionStr: string;
  VidPid: TPair<string, string>;
  BusDeviceNum: TPair<string, string>;
  BusCounter: Integer;
  DeviceCounter: Integer;
begin
  CoInitialize(nil);
  try
    WriteLn('Connecting to WMI...');
    try
      WMIServices := CreateOleObject('WbemScripting.SWbemLocator');
      WMIObjectSet := WMIServices.ConnectServer('localhost', 'root\CIMV2').ExecQuery(
        'SELECT PNPDeviceID, Manufacturer, Caption, ConfigManagerErrorCode FROM Win32_PnPEntity WHERE PNPDeviceID LIKE "USB\\%" AND ConfigManagerErrorCode = 0');
    except
      on E: Exception do
      begin
        Writeln('Error during WMI connection or query: ', E.Message);
        Exit;
      end;
    end;

    BusCounter := 1;
    DeviceCounter := 0;

    WriteLn('Query executed. Mimicking lsusb output...');
    WriteLn;

    Enum := IUnknown(WMIObjectSet._NewEnum) as IEnumVariant;

    try
      // The fix is right here: pass the 'Value' variable, not the literal '1'
      while Enum.Next(1, WMIObject, Value) = 0 do
      begin
        PnPDeviceIDStr := '';
        ManufacturerStr := '<unknown>';
        CaptionStr := '<unknown>';

        try
          PropValue := WMIObject.Properties_.Item('PNPDeviceID');
          if not VarIsNull(PropValue.Value) then
            PnPDeviceIDStr := VarToStr(PropValue.Value);

          PropValue := WMIObject.Properties_.Item('Manufacturer');
          if not VarIsNull(PropValue.Value) then
            ManufacturerStr := VarToStr(PropValue.Value);

          PropValue := WMIObject.Properties_.Item('Caption');
          if not VarIsNull(PropValue.Value) then
            CaptionStr := VarToStr(PropValue.Value);

          VidPid := ExtractVidPid(PnPDeviceIDStr);

          BusDeviceNum := GetBusAndDeviceNumber(BusCounter, DeviceCounter);

          Writeln(Format('Bus %s Device %s: ID %s:%s %s %s', [
            BusDeviceNum.Key,
            BusDeviceNum.Value,
            VidPid.Key,
            VidPid.Value,
            ManufacturerStr,
            CaptionStr
          ]));

        except
          on E: Exception do
          begin
            Writeln('Error processing WMI object: ', E.Message);
            try
              Writeln('WMI Object Path: ', WMIObject.Path_.Path);
            except
              on E2: Exception do
                Writeln('Could not retrieve WMI Object Path: ', E2.Message);
            end;
          end;
        end;
        WMIObject := Unassigned;
      end;
      WriteLn;
      WriteLn('Finished enumerating devices.');
    finally
      try
        if Assigned(Enum) then
          Enum := nil;
      except
        on E: Exception do
          Writeln('Error releasing IEnumVariant: ', E.Message);
      end;

      try
        if not VarIsEmpty(WMIObjectSet) then
          WMIObjectSet := Unassigned;
      except
        on E: Exception do
          Writeln('Error releasing WMIObjectSet: ', E.Message);
      end;

      try
        if not VarIsEmpty(WMIServices) then
          WMIServices := Unassigned;
      except
        on E: Exception do
          Writeln('Error releasing WMIServices: ', E.Message);
      end;
    end;
  finally
    try
//      CoUninitialize;
    except
      on E: Exception do
        Writeln('** CRITICAL CLEANUP ERROR ** Error during CoUninitialize: ', E.Message);
    end;
  end;
end;

begin
  try
    //ListVideoUSBDevices;
    ListUSBDevices;
    WriteLn('Press Enter to continue...');
    ReadLn;
  except
    on E: Exception do
      Writeln(E.ClassName, ':: ', E.Message);
  end;
end.
