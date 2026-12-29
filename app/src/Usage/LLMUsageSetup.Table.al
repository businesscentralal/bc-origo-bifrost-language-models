namespace Origo.Bifrost.LanguageModels;

/// <summary>Company-level options for anonymized daily compression.</summary>
table 10035442 "LLM Usage Setup ori"
{
    Caption = 'LLM Usage Setup', Comment = 'is-IS=Uppsetning mállíkananotkunar';
    DataClassification = SystemMetadata;
    Extensible = false;
    AllowInCustomizations = AsReadWrite;
    InherentPermissions = r;
    InherentEntitlements = r;
    fields
    {
        field(1; "Primary Key"; Code[10])
        {
            Caption = 'Primary Key', Comment = 'is-IS=Aðallykill';
        }
        field(2; "Compress After Days"; Integer)
        {
            Caption = 'Compress After Days', Comment = 'is-IS=Þjappa eftir daga';
            InitValue = 30;
            MinValue = 1;
            ToolTip = 'Specifies how many days of detailed calls to keep before compression.', Comment = 'is-IS=Tilgreinir hversu marga daga á að geyma nákvæmar kallfærslur fyrir þjöppun.';
        }
        field(3; "Keep User in Daily Totals"; Boolean)
        {
            Caption = 'Keep User in Daily Totals', Comment = 'is-IS=Geyma notanda í dagsamtölum';
            ToolTip = 'Specifies whether compressed rows retain the user identity. Off by default.', Comment = 'is-IS=Tilgreinir hvort þjappaðar færslur geymi auðkenni notanda. Sjálfgefið er slökkt.';
        }
        field(4; "Record Usage"; Boolean)
        {
            Caption = 'Record LLM Usage', Comment = 'is-IS=Skrá notkun mállíkana';
            InitValue = false;
            ToolTip = 'Specifies whether every language model call writes a usage row, a metadata-only Request Log row and telemetry. Off by default; the provider-call Request Log rows are written either way.', Comment = 'is-IS=Tilgreinir hvort hvert mállíkanskall skrái notkunarfærslu, beiðniskrárfærslu án innihalds og fjarmælingu. Sjálfgefið er slökkt; beiðniskrárfærslur kalla til veitanda eru skráðar hvort sem er.';
        }
    }
    keys { key(PK; "Primary Key") { Clustered = true; } }

    /// <summary>True when usage recording is switched on for the company. Off by default (#197).</summary>
    [InherentPermissions(PermissionObjectType::TableData, Database::"LLM Usage Setup ori", 'R', InherentPermissionsScope::Both)]
    internal procedure IsRecordingEnabled(): Boolean
    var
        UsageSetup: Record "LLM Usage Setup ori";
    begin
        if not UsageSetup.Get() then
            exit(false);
        exit(UsageSetup."Record Usage");
    end;

    /// <summary>Creates the company setup with the default compression period when absent.</summary>
    internal procedure EnsureDefault()
    begin
        if Get() then
            exit;
        Init();
        "Compress After Days" := 30;
        Insert(true);
    end;
}
