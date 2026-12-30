namespace Origo.Bifrost.LanguageModels.Test;

using Origo.Bifrost;
using Origo.Bifrost.LanguageModels;

/// <summary>Stands in for Orchestrator: observes Budget Reached and matches event lines. Can fail, contained or not.</summary>
codeunit 96188 "LLM 218 Listener"
{
    Access = Internal;
    EventSubscriberInstance = Manual;
    SingleInstance = true;

    var
        Occurrences: List of [Text];
        MainModels: List of [Code[20]];
        Matches: Dictionary of [Code[20], Integer];
        LineFilters: Dictionary of [Code[20], Text];
        FailContained: Boolean;
        FailRaw: Boolean;
        WriteMarker: Boolean;
        MarkerTok: Label 'LLM218-MARKER', Locked = true;
        FailureTok: Label 'LLM218 listener failure', Locked = true;

    /// <summary>Forgets everything seen and every line.</summary>
    procedure Reset()
    begin
        Clear(Occurrences);
        Clear(MainModels);
        Clear(Matches);
        Clear(LineFilters);
        FailContained := false;
        FailRaw := false;
        WriteMarker := false;
    end;

    /// <summary>Adds an event line: its setup code and the model filter of the line.</summary>
    procedure AddLine(SetupCode: Code[20]; ModelFilter: Text)
    begin
        LineFilters.Set(SetupCode, ModelFilter);
        Matches.Set(SetupCode, 0);
    end;

    /// <summary>Makes the listener fail: contained, or passed on to the reporter.</summary>
    procedure SetFailure(Contained: Boolean; Raw: Boolean)
    begin
        FailContained := Contained;
        FailRaw := Raw;
    end;

    /// <summary>Makes the listener write a row in the reporter's transaction.</summary>
    procedure SetWriteMarker()
    begin
        WriteMarker := true;
    end;

    /// <summary>Number of occurrences seen.</summary>
    procedure Count(): Integer
    begin
        exit(Occurrences.Count());
    end;

    /// <summary>The Values of one occurrence.</summary>
    procedure ValuesOf(Index: Integer) Result: JsonObject
    begin
        Result.ReadFrom(Occurrences.Get(Index));
    end;

    /// <summary>The model of the main record of one occurrence.</summary>
    procedure MainModel(Index: Integer): Code[20]
    begin
        exit(MainModels.Get(Index));
    end;

    /// <summary>How often a line matched.</summary>
    procedure LineMatches(SetupCode: Code[20]): Integer
    begin
        exit(Matches.Get(SetupCode));
    end;

    /// <summary>True when the listener's own write is in the database.</summary>
    procedure MarkerExists(): Boolean
    var
        Setting: Record "LLM Budget Setting ori";
    begin
        exit(Setting.Get(CopyStr(MarkerTok, 1, 20)));
    end;

    [EventSubscriber(ObjectType::Codeunit, Codeunit::"Bifrost Events ori", OnBifrostEvent, '', false, false)]
    local procedure Observe(EventType: Enum "Bifrost Event Type ori"; MainRecord: RecordRef; Values: JsonObject; var Handled: Boolean)
    var
        LanguageModel: Record "Bifrost Language Model ori";
        TempLine: Record "Bifrost Language Model ori" temporary;
        Setting: Record "LLM Budget Setting ori";
        BudgetSetup: Interface "Bifrost Event Setup ori";
        SetupCode: Code[20];
        Json: Text;
        IsMatch: Boolean;
    begin
        if EventType <> EventType::"Budget Reached" then
            exit;
        Values.WriteTo(Json);
        Occurrences.Add(Json);
        MainRecord.SetTable(LanguageModel);
        MainModels.Add(LanguageModel.Code);
        BudgetSetup := EventType;
        foreach SetupCode in LineFilters.Keys() do begin
            // A temporary copy: the listener needs no read right to apply the line's model filter.
            TempLine.Reset();
            TempLine.DeleteAll();
            TempLine.Code := LanguageModel.Code;
            TempLine.Insert();
            TempLine.SetFilter(Code, LineFilters.Get(SetupCode));
            IsMatch := not TempLine.IsEmpty();
            BudgetSetup.CheckMatch(SetupCode, MainRecord, Values, IsMatch);
            if IsMatch then
                Matches.Set(SetupCode, Matches.Get(SetupCode) + 1);
        end;
        if WriteMarker then begin
            Setting."Setup Code" := CopyStr(MarkerTok, 1, 20);
            Setting.Insert();
        end;
        if FailContained then
            if not TryFail() then
                ClearLastError();
        if FailRaw then
            Error(FailureTok);
        Handled := true;
    end;

    [TryFunction]
    local procedure TryFail()
    begin
        Error(FailureTok);
    end;
}
