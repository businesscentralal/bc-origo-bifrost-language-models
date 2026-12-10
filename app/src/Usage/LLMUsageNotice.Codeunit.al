namespace Origo.Bifrost.LanguageModels;

/// <summary>Tells the user on the usage pages that recording is off and offers the setup page (#197).</summary>
codeunit 10035450 "LLM Usage Notice ori"
{
    Access = Internal;

    /// <summary>Shows the notification when usage recording is off; nothing otherwise.</summary>
    procedure ShowIfRecordingOff()
    var
        UsageSetup: Record "LLM Usage Setup ori";
        RecordingOffNotification: Notification;
    begin
        if UsageSetup.IsRecordingEnabled() then
            exit;
        RecordingOffNotification.Id := RecordingOffNoticeIdTok();
        RecordingOffNotification.Message(RecordingOffMsg);
        RecordingOffNotification.Scope := NotificationScope::LocalScope;
        RecordingOffNotification.AddAction(OpenSetupLbl, Codeunit::"LLM Usage Notice ori", 'OpenUsageSetup');
        RecordingOffNotification.Send();
    end;

    /// <summary>Notification action: opens LLM Usage Setup where recording is switched on.</summary>
    procedure OpenUsageSetup(RecordingOffNotification: Notification)
    begin
        Page.Run(Page::"LLM Usage Setup ori");
    end;

    local procedure RecordingOffNoticeIdTok(): Guid
    var
        NoticeId: Guid;
    begin
        Evaluate(NoticeId, '3f0d6f6a-4a3e-4d52-9a57-197000000001');
        exit(NoticeId);
    end;

    var
        RecordingOffMsg: Label 'LLM usage recording is off. New calls are not added to this list. Switch on Record LLM Usage in LLM Usage Setup to record them.', Comment = 'is-IS=Skráning mállíkananotkunar er slökkt. Ný köll bætast ekki við þennan lista. Kveiktu á Skrá notkun mállíkana í uppsetningu mállíkananotkunar til að skrá þau.';
        OpenSetupLbl: Label 'Open LLM Usage Setup', Comment = 'is-IS=Opna uppsetningu mállíkananotkunar';
}
