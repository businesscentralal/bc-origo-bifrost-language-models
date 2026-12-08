namespace Origo.Bifrost.LanguageModels.Test;

using Origo.Bifrost.LanguageModels;

/// <summary>Adds a local-only provider to verify setup readiness without any credentials.</summary>
enumextension 96091 "LangModel 189 Status Mock" extends "Bifrost LangModel Prov. ori"
{
    value(96091; "Status Mock")
    {
        Caption = 'Status Mock', Locked = true;
        Implementation = "Bifrost LangModel Provider ori" = "LangModel 189 Status Mock";
    }
}
