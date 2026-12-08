namespace Origo.Bifrost.LanguageModels.Test;

using Origo.Bifrost.LanguageModels;

/// <summary>Metadata-only provider for setup status: fails if status ever tries to send a prompt.</summary>
codeunit 96090 "LangModel 189 Status Mock" implements "Bifrost LangModel Provider ori"
{
    /// <summary>Provides local no-key metadata; refuses execution and all unsupported operations.</summary>
    procedure Execute(var Argument: Record "Bifrost Chat Argument ori" temporary)
    begin
        case Argument."Procedure Type" of
            Argument."Procedure Type"::HasExternalEndpoint,
            Argument."Procedure Type"::RequiresApiKey:
                Argument."Result Boolean" := false;
            Argument."Procedure Type"::CompletePrompt,
            Argument."Procedure Type"::SendChatMessage,
            Argument."Procedure Type"::TestConnection:
                Error('Status must read metadata only.');
            else begin
                Argument."Result Boolean" := false;
                Argument.SetResultText('');
            end;
        end;
    end;
}
