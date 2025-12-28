program uptime;

{$APPTYPE CONSOLE}

uses
  System.SysUtils,
  Windows;

function FormatUptime(UptimeMS: UInt64): string;
var
  TotalSecs, Days, Hours, Minutes: UInt64;
begin
  TotalSecs := UptimeMS div 1000;
  Days := TotalSecs div 86400;
  Hours := (TotalSecs mod 86400) div 3600;
  Minutes := (TotalSecs mod 3600) div 60;

  Result := Format('%d day(s), %d hour(s), %d min(s)', [Days, Hours, Minutes]);
end;

procedure ShowUptime;
var
  SysTime: TSystemTime;
  UptimeMS: UInt64;
  TimeStr: string;
begin
  // Current local time
  GetLocalTime(SysTime);
  TimeStr := FormatDateTime('hh:nn:ss', SystemTimeToDateTime(SysTime));

  // System uptime (ms since boot)
  UptimeMS := GetTickCount64;

  Writeln(Format('%s up %s', [TimeStr, FormatUptime(UptimeMS)]));
end;

begin
  try
    ShowUptime;
  except
    on E: Exception do
      Writeln('Error: ', E.Message);
  end;

  Write('Press Enter to exit...');
  Readln;
end.

