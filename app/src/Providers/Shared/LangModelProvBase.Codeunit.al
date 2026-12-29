namespace Origo.Bifrost.LanguageModels;
using Origo.Bifrost;
using System.Text;

/// <summary>
/// Shared helper procedures for Bifrost Chat language-model providers: config resolution,
/// service-key permission checks, token-usage parsing and multi-modal message building.
/// </summary>
codeunit 10035410 "LangModel Prov. Base ori"
{
    Access = Internal;

    var
        PromptAuthErr: Label 'The language model provider refused authentication.', Comment = 'is-IS=Veitandi mállíkansins hafnaði auðkenningu.';
        PromptRetryErr: Label 'The language model provider is temporarily unavailable.', Comment = 'is-IS=Veitandi mállíkansins er tímabundið ekki tiltækur.';
        PromptProviderErr: Label 'The language model provider could not complete the prompt.', Comment = 'is-IS=Veitandi mállíkansins gat ekki unnið kvaðninguna.';
        PromptReasonTxt: Label '%1 Provider reason: %2', Comment = '%1 = localized failure, %2 = redacted provider diagnostic, is-IS=%1 Ástæða veitanda: %2';
        PromptAnswerExpectedTxt: Label 'an answer from the language model', Comment = 'is-IS=svar frá mállíkaninu';
        PromptSetupNextStepTxt: Label 'Check the Base URL, model and API key setup on the Bifrost Language Model card; use Bifrost App Secrets to set the API key, then try Test Connection.', Comment = 'is-IS=Athugaðu grunnslóð, líkan og uppsetningu API-lykils á spjaldi Bifröst mállíkans. Stilltu API-lykilinn í leyndarmálum forrita Bifröst og veldu síðan Prófa tengingu.';
        PromptRetryNextStepTxt: Label 'Wait and retry. If the failure persists, check the provider status and the limits on the Bifrost Language Model card.', Comment = 'is-IS=Bíddu og reyndu aftur. Ef villan kemur aftur skaltu athuga stöðu veitandans og takmarkanir á spjaldi Bifröst mállíkans.';
        PromptBlockedNextStepTxt: Label 'Ask an administrator to enable Allow HttpClient Requests for Bifrost Language Models in Extension Management, then retry.', Comment = 'is-IS=Biddu kerfisstjóra um að virkja Leyfa HttpClient-beiðnir fyrir Bifröst mállíkön í viðbótastjórnun og reyndu síðan aftur.';
        PromptRetryWhenTxt: Label 'The provider returns HTTP 408 or 5xx, or the request times out or cannot reach the provider.', Locked = true;
        PromptBlockedWhenTxt: Label 'Allow HttpClient Requests is disabled for the app.', Comment = 'is-IS=Leyfa HttpClient-beiðnir er óvirkt fyrir forritið.';
        PromptProviderWhenTxt: Label 'The provider refuses the request or returns an invalid response, including an unsupported file.', Comment = 'is-IS=Veitandinn hafnar beiðninni eða skilar ógildu svari, þar á meðal vegna skráar sem er ekki studd.';
        HttpClientBlockedMsg: Label 'HttpClient calls are blocked in this environment. An administrator must allow AL HttpClient requests.', Comment = 'is-IS=HttpClient-köll eru lokuð í þessu umhverfi. Kerfisstjóri þarf að leyfa AL HttpClient-beiðnir.';
        UnsupportedImageErr: Label 'This language model accepts only PNG and JPEG images.', Comment = 'is-IS=Þetta mállíkan tekur aðeins við PNG- og JPEG-myndum.';
        UnsupportedImageWhenTxt: Label 'The file mimeType is an image other than image/png or image/jpeg.', Comment = 'is-IS=mimeType skráarinnar er mynd sem er hvorki image/png né image/jpeg.';
        UnsupportedImageExpectedTxt: Label 'image/png or image/jpeg', Comment = 'is-IS=image/png eða image/jpeg';
        UnsupportedImageNextStepTxt: Label 'Send a PNG or JPEG image, or send a PDF or another document instead of this image type. No request was sent.', Comment = 'is-IS=Sendu PNG- eða JPEG-mynd, eða sendu PDF eða annað skjal í stað þessarar myndgerðar. Engin beiðni var send.';
        OversizeFileErr: Label 'The file is larger than the language model file size limit.', Comment = 'is-IS=Skráin er stærri en stærðartakmörk mállíkansins.';
        OversizeFileWhenTxt: Label 'The decoded file is larger than the language model file size limit.', Comment = 'is-IS=Afkóðuð skrá er stærri en stærðartakmörk mállíkansins.';
        OversizeFileExpectedTxt: Label 'a file within the language model file size limit', Comment = 'is-IS=skrá innan stærðartakmarka mállíkansins';
        OversizeFileNextStepTxt: Label 'Reduce the file size. No request was sent.', Comment = 'is-IS=Minnkaðu skrána. Engin beiðni var send.';
        TotalOversizeErr: Label 'The attached files total %1 bytes, which is over the %2 byte cap.', Comment = 'is-IS=Viðhengdu skrárnar eru samtals %1 bæti, sem er yfir hámarkinu %2 bæti.';
        TotalOversizeWhenTxt: Label 'The decoded size of all attached files together is larger than the total file size cap.', Comment = 'is-IS=Afkóðuð stærð allra viðhengdra skráa saman er stærri en heildarstærðartakmörkin.';
        TotalOversizeExpectedTxt: Label 'at most %1 bytes in total', Comment = 'is-IS=í mesta lagi %1 bæti samtals';
        TotalOversizeNextStepTxt: Label 'Remove or reduce files so the total decoded size is within the cap. No request was sent.', Comment = 'is-IS=Fjarlægðu eða minnkaðu skrár svo heildarstærðin sé innan hámarksins. Engin beiðni var send.';
        NotBase64Err: Label 'The file data is not valid Base64.', Comment = 'is-IS=Gögn skrárinnar eru ekki gilt Base64.';
        NotBase64WhenTxt: Label 'The file data cannot be decoded as Base64.', Comment = 'is-IS=Ekki er hægt að afkóða gögn skrárinnar sem Base64.';
        NotBase64ReceivedTok: Label 'not base64', Locked = true;
        NotBase64ExpectedTxt: Label 'the file content, Base64-encoded', Comment = 'is-IS=efni skrárinnar, Base64-kóðað';
        NotBase64NextStepTxt: Label 'Send the file content as standard Base64 in data (no line breaks, no data: prefix). No request was sent.', Comment = 'is-IS=Sendu efni skrárinnar sem venjulegt Base64 í data (án línuskila og án data: forskeytis). Engin beiðni var send.';
        WrongTypeErr: Label 'The file content does not match its mimeType.', Comment = 'is-IS=Efni skrárinnar passar ekki við mimeType hennar.';
        WrongTypeWhenTxt: Label 'The decoded file does not start with the signature of the declared PDF, PNG or JPEG type.', Comment = 'is-IS=Afkóðuð skráin byrjar ekki á auðkenni uppgefinnar PDF-, PNG- eða JPEG-gerðar.';
        WrongTypeReceivedTok: Label 'content is not %1', Locked = true;
        WrongTypeExpectedTxt: Label 'content that matches the declared mimeType', Comment = 'is-IS=efni sem passar við uppgefna mimeType';
        WrongTypeNextStepTxt: Label 'Send a file whose content is of the declared type, or correct mimeType. No request was sent.', Comment = 'is-IS=Sendu skrá sem er af uppgefinni gerð, eða leiðréttu mimeType. Engin beiðni var send.';
        UnsupportedAttachmentErr: Label 'The %1 provider cannot take the attached file %2 (%3).', Comment = '%1 = provider name, %2 = file name, %3 = MIME type, is-IS=Veitandinn %1 getur ekki tekið við viðhengdu skránni %2 (%3).';
        UnsupportedAttachmentWhenTxt: Label 'The language model uses an OpenAI-compatible endpoint that takes text files, JSON, PNG and JPEG, and the attached file is of another type, for example a PDF. No request is sent.', Comment = 'is-IS=Mállíkanið notar OpenAI-samhæfðan endapunkt sem tekur við textaskrám, JSON, PNG og JPEG og viðhengda skráin er af annarri gerð, til dæmis PDF. Engin beiðni er send.';
        UnsupportedAttachmentExpectedTxt: Label 'a text file (text/*), application/json, PNG or JPEG', Comment = 'is-IS=textaskrá (text/*), application/json, PNG eða JPEG';
        UnsupportedAttachmentNextStepTxt: Label 'Send the content as a text file, or use a language model whose provider takes this file type. No request was sent.', Comment = 'is-IS=Sendu efnið sem textaskrá, eða notaðu mállíkan þar sem veitandinn tekur við þessari skráargerð. Engin beiðni var send.';
        UnsupportedAttachmentKindTok: Label 'unsupportedAttachment', Locked = true;
        FileIndexTok: Label 'files[%1]', Locked = true;
        NotBase64KindTok: Label 'notBase64', Locked = true;
        WrongTypeKindTok: Label 'wrongType', Locked = true;
        ProviderParameterTok: Label 'provider', Locked = true;
        UploadStageTok: Label 'upload', Locked = true;
        UploadStageReceivedTxt: Label 'file upload', Comment = 'is-IS=skráarupphleðsla';
        ResponsesStageTok: Label 'responses', Locked = true;
        ResponsesStageReceivedTxt: Label 'responses request', Comment = 'is-IS=svarbeiðni';
        FileParameterTok: Label 'file', Locked = true;
        FilesParameterTok: Label 'files', Locked = true;
        UnsupportedImageKindTok: Label 'unsupportedImage', Locked = true;
        OversizeKindTok: Label 'oversize', Locked = true;
        TotalOversizeKindTok: Label 'totalOversize', Locked = true;
        CopilotNotRegisteredErr: Label 'The Bifrost Copilot capability is not registered in this environment.', Comment = 'is-IS=Bifröst Copilot-getan er ekki skráð í þessu umhverfi.';
        CopilotNotRegisteredWhenTxt: Label 'The language model''s provider is Copilot and the Bifrost Copilot capability is missing from the Copilot & agent capabilities page. No request was sent.', Comment = 'is-IS=Veitandi mállíkansins er Copilot og Bifröst Copilot-getuna vantar á síðuna Copilot og eiginleikar fulltrúa. Engin beiðni var send.';
        CopilotNotRegisteredNextStepTxt: Label 'Ask an administrator to reinstall Bifrost Language Models so the Bifrost Copilot capability is registered, then set it to Active on the Copilot & agent capabilities page.', Comment = 'is-IS=Biddu kerfisstjóra um að setja Bifröst mállíkön upp aftur svo að Bifröst Copilot-getan skráist, og stilla hana síðan á Virkt á síðunni Copilot og eiginleikar fulltrúa.';
        CopilotNotActiveErr: Label 'The Bifrost Copilot capability is not active.', Comment = 'is-IS=Bifröst Copilot-getan er ekki virk.';
        CopilotNotActiveWhenTxt: Label 'The language model''s provider is Copilot and Bifrost Copilot is not active on the Copilot & agent capabilities page. No request was sent.', Comment = 'is-IS=Veitandi mállíkansins er Copilot og Bifröst Copilot-getan er ekki virk á síðunni Copilot og eiginleikar fulltrúa. Engin beiðni var send.';
        CopilotNotActiveNextStepTxt: Label 'Ask an administrator to set Bifrost Copilot to Active on the Copilot & agent capabilities page, then retry.', Comment = 'is-IS=Biddu kerfisstjóra um að stilla Bifröst Copilot á Virkt á síðunni Copilot og eiginleikar fulltrúa og reyndu síðan aftur.';
        CopilotCapabilityExpectedTxt: Label 'an active Bifrost Copilot capability', Comment = 'is-IS=virk Bifröst Copilot-geta';
        CopilotSessionErr: Label 'Copilot cannot run in this session. Business Central runs Microsoft-managed Copilot only in an interactive client session, not over MCP, API, OData or web services, and not in a background session.', Comment = 'is-IS=Copilot getur ekki keyrt í þessari lotu. Business Central keyrir Copilot í umsjá Microsoft aðeins í gagnvirkri biðlaralotu, ekki um MCP, API, OData eða vefþjónustur og ekki í bakgrunnslotu.';
        CopilotSessionWhenTxt: Label 'The language model''s provider is Copilot and the call runs over MCP, API, OData or web services, in the job queue or in another background session. No request was sent.', Comment = 'is-IS=Veitandi mállíkansins er Copilot og kallið keyrir um MCP, API, OData eða vefþjónustur, í verkbiðröð eða í annarri bakgrunnslotu. Engin beiðni var send.';
        CopilotSessionExpectedTxt: Label 'an interactive Business Central client session', Comment = 'is-IS=gagnvirk biðlaralota í Business Central';
        CopilotSessionNextStepTxt: Label 'Send roleCode with a language model whose provider is not Copilot (OpenAI, Azure OpenAI, Custom LLM, Anthropic, Google or xAI), or use the Copilot language model from Bifrost Chat in the Business Central client.', Comment = 'is-IS=Sendu roleCode með mállíkani þar sem veitandinn er ekki Copilot (OpenAI, Azure OpenAI, Custom LLM, Anthropic, Google eða xAI), eða notaðu Copilot-mállíkanið úr Bifröst spjalli í biðlara Business Central.';
        CopilotCallErr: Label 'The Copilot service could not complete the prompt.', Comment = 'is-IS=Copilot-þjónustan gat ekki afgreitt kvaðninguna.';
        CopilotCallWhenTxt: Label 'Business Central''s managed Azure OpenAI call for Copilot fails or is refused. The answer keeps the status and a redacted reason.', Comment = 'is-IS=Kall Business Central í Azure OpenAI í umsjá Microsoft fyrir Copilot mistekst eða er hafnað. Svarið geymir stöðukóðann og ástæðu þar sem viðkvæmar upplýsingar hafa verið fjarlægðar.';
        CopilotCallNextStepTxt: Label 'Check that Bifrost Copilot is active on the Copilot & agent capabilities page and that the prompt carries no file, then retry. If it still fails, use a language model with another provider.', Comment = 'is-IS=Athugaðu hvort Bifröst Copilot-getan sé virk á síðunni Copilot og eiginleikar fulltrúa og að kvaðningunni fylgi engin skrá, og reyndu síðan aftur. Ef villan er viðvarandi skaltu nota mállíkan frá öðrum veitanda.';
        CopilotRetryNextStepTxt: Label 'Wait and retry. If the failure persists, use a language model with another provider.', Comment = 'is-IS=Bíddu og reyndu aftur. Ef villan er viðvarandi skaltu nota mállíkan frá öðrum veitanda.';
        CopilotRetryWhenTxt: Label 'Business Central''s managed Azure OpenAI call for Copilot returns HTTP 408, 429 or 5xx.', Comment = 'is-IS=Kall Business Central í Azure OpenAI í umsjá Microsoft fyrir Copilot skilar HTTP 408, 429 eða 5xx.';
        CopilotNotRegisteredKindTok: Label 'copilotNotRegistered', Locked = true;
        CopilotNotActiveKindTok: Label 'copilotNotActive', Locked = true;
        CopilotSessionKindTok: Label 'copilotSession', Locked = true;
        CopilotCallKindTok: Label 'copilotCall', Locked = true;
        CopilotReceivedTok: Label 'copilot', Locked = true;
        CopilotSessionTokensTok: Label '|api|odata|odatav4|soap|management|background|', Locked = true;
        RoleCodeParameterTok: Label 'roleCode', Locked = true;
        ImageNotSupportedErr: Label 'The language model %1 (%2) cannot read images.', Comment = '%1 = language model code, %2 = model name, is-IS=Mállíkanið %1 (%2) getur ekki lesið myndir.';
        ImageNotSupportedWhenTxt: Label 'An image is attached and the provider refuses it because the model cannot read images. Image support is not stored on the language model card: Bifrost recognises the refusal in the provider answer (HTTP 4xx that names image, vision or multimodal input as not supported) and returns this error instead of the provider failure.', Comment = 'is-IS=Mynd er meðfylgjandi og veitandinn hafnar henni vegna þess að líkanið getur ekki lesið myndir. Myndstuðningur er ekki skráður á spjaldi mállíkansins: Bifröst þekkir höfnunina í svari veitandans (HTTP 4xx sem segir að inntak með mynd, sjón eða fleiri miðlunarleiðum (multimodal) sé ekki stutt) og skilar þessari villu í stað villu veitandans.';
        ImageNotSupportedExpectedTxt: Label 'a language model that accepts images', Comment = 'is-IS=mállíkan sem tekur við myndum';
        ImageNotSupportedNextStepTxt: Label 'Send roleCode with a language model that accepts images, for example %1, or send the content as text or PDF instead of an image.', Comment = '%1 = language model codes or a provider description, is-IS=Sendu roleCode með mállíkani sem tekur við myndum, til dæmis %1, eða sendu efnið sem texta eða PDF í stað myndar.';
        ImageNotSupportedAnyModelTxt: Label 'a language model with a vision model from OpenAI, Azure OpenAI, Anthropic, Google or xAI', Comment = 'is-IS=mállíkan með sjónlíkani frá OpenAI, Azure OpenAI, Anthropic, Google eða xAI';
        AccountClassCreditTok: Label 'ProviderAccountCredit', Locked = true;
        AccountClassRateTok: Label 'ProviderRateLimited', Locked = true;
        AccountClassAccessTok: Label 'ProviderAccessDenied', Locked = true;
        AccountClassKeyTok: Label 'providerAccountClass', Locked = true;
        ProviderReasonKeyTok: Label 'providerReason', Locked = true;
        ProviderFallbackTxt: Label 'language model provider', Comment = 'is-IS=mállíkansveitanda';
        ConfiguredModelTxt: Label 'the configured model', Comment = 'is-IS=stillta mállíkanið';
        NamedModelTxt: Label 'model %1', Comment = '%1 = model name, is-IS=líkanið %1';
        AccountCreditErr: Label 'The %1 account has no available credit for %2. A Business Central administrator should check billing for this provider account, then try again.', Comment = '%1 = provider, %2 = model, is-IS=Reikningurinn hjá %1 á enga inneign fyrir %2. Kerfisstjóri í Business Central ætti að athuga greiðslur og inneign á reikningi veitandans og reyna síðan aftur.';
        AccountCreditWhenTxt: Label 'The provider reports an exhausted credit balance, an exceeded quota or an inactive billing account (providerReason ProviderAccountCredit). The top-level code is PreconditionFailed.', Locked = true;
        AccountCreditNextStepTxt: Label 'Ask a Business Central administrator to check billing and credit for this provider account, then send the same request again.', Comment = 'is-IS=Biddu kerfisstjóra í Business Central að athuga greiðslur og inneign á reikningi veitandans og sendu síðan sömu beiðni aftur.';
        AccountRateErr: Label 'The %1 account is rate limited for %2. Wait a moment and try again. If it continues, a Business Central administrator should check the usage limits of this provider account.', Comment = '%1 = provider, %2 = model, is-IS=Reikningurinn hjá %1 er takmarkaður vegna álags fyrir %2. Bíddu augnablik og reyndu aftur. Haldi þetta áfram ætti kerfisstjóri í Business Central að athuga notkunarmörk á reikningi veitandans.';
        AccountRateWhenTxt: Label 'The provider answers HTTP 429 without a billing or access signal (providerReason ProviderRateLimited). The top-level code is Retryable.', Locked = true;
        AccountRateNextStepTxt: Label 'Wait a moment and send the same request again. If it keeps failing, check the usage limits of the provider account.', Comment = 'is-IS=Bíddu augnablik og sendu sömu beiðni aftur. Ef það heldur áfram að mistakast skaltu athuga notkunarmörk á reikningi veitandans.';
        AccountAccessErr: Label 'The %1 account is not allowed to use %2. A Business Central administrator should check the credentials and the model access of this provider account, then try again.', Comment = '%1 = provider, %2 = model, is-IS=Reikningurinn hjá %1 má ekki nota %2. Kerfisstjóri í Business Central ætti að athuga auðkenni og aðgang þessa reiknings að líkaninu og reyna síðan aftur.';
        AccountAccessWhenTxt: Label 'The provider answers HTTP 401 or 403, or says the model is not available to the account (providerReason ProviderAccessDenied). The top-level code is PermissionDenied.', Locked = true;
        AccountAccessNextStepTxt: Label 'Ask a Business Central administrator to check the API key and the model access of this provider account on the Bifrost Language Model card, then send the same request again.', Comment = 'is-IS=Biddu kerfisstjóra í Business Central að athuga API-lykilinn og aðgang reikningsins að líkaninu á spjaldi Bifröst mállíkans og sendu síðan sömu beiðni aftur.';
        RoleCodeListSeparatorTok: Label ', ', Locked = true;
        RoleCodeParamTok: Label 'roleCode', Locked = true;

    /// <summary>Builds a safe prompt failure from transport metadata, never a provider body or exception.</summary>
    procedure BuildPromptError(HttpStatus: Integer; HttpBlocked: Boolean) Response: JsonObject
    begin
        Response := BuildPromptError(HttpStatus, HttpBlocked, '');
    end;

    /// <summary>Builds a safe prompt failure and keeps only a sanitised provider error code.</summary>
    procedure BuildPromptError(HttpStatus: Integer; HttpBlocked: Boolean; ProviderErrorCode: Text) Response: JsonObject
    begin
        Response := BuildPromptError(HttpStatus, HttpBlocked, ProviderErrorCode, '');
    end;

    /// <summary>Marks a prompt failure as raised by the provider file upload, so the cause is visible to the caller. The marker is a fixed token, never provider text.</summary>
    procedure MarkUploadStage(var Response: JsonObject)
    begin
        if not Response.Contains('providerStage') then
            Response.Add('providerStage', UploadStageTok);
    end;

    /// <summary>Marks a prompt failure as raised by the provider Responses request (the prompt hop, not the file upload). A stage already set is kept. The marker is a fixed token, never provider text.</summary>
    procedure MarkResponsesStage(var Response: JsonObject)
    begin
        if not Response.Contains('providerStage') then
            Response.Add('providerStage', ResponsesStageTok);
    end;

    /// <summary>
    /// True when a provider response carries an error. A JSON null error is not an error: the OpenAI-style
    /// Responses API (xAI included) returns "error": null in every successful response (#125).
    /// </summary>
    procedure HasProviderError(Response: JsonObject): Boolean
    var
        ErrorToken: JsonToken;
    begin
        if not Response.Get('error', ErrorToken) then
            exit(false);
        if ErrorToken.IsValue() then
            exit(not ErrorToken.AsValue().IsNull());
        exit(true);
    end;

    /// <summary>Removes a JSON null error from a successful provider response so every caller reads it as a success (#125).</summary>
    procedure RemoveNullError(var Response: JsonObject)
    var
        ErrorToken: JsonToken;
    begin
        if not Response.Get('error', ErrorToken) then
            exit;
        if ErrorToken.IsValue() then
            if ErrorToken.AsValue().IsNull() then
                Response.Remove('error');
    end;

    /// <summary>Preserves only allowlisted diagnostic words from a non-authentication provider failure reason. An account failure (credit, rate limit, access) keeps only its class and an allowlisted provider code (#215).</summary>
    procedure BuildPromptError(HttpStatus: Integer; HttpBlocked: Boolean; ProviderErrorCode: Text; ProviderReason: Text) Response: JsonObject
    var
        ErrorCode: Enum "Bifrost Error Code ori";
        MessageText: Text;
        NextStep: Text;
        SafeCode: Text;
        AccountClass: Text;
    begin
        GetPromptFailure(HttpStatus, HttpBlocked, ErrorCode, MessageText, NextStep);
        Response.Add('error', MessageText);
        Response.Add('providerStatus', HttpStatus);
        Response.Add('httpBlocked', HttpBlocked);
        if not HttpBlocked then
            AccountClass := ResolveAccountClass(HttpStatus, ProviderReason);
        SafeCode := AcceptProviderCodeToken(ProviderErrorCode);
        if AccountClass <> '' then
            if not IsAllowedProviderCode(SafeCode) then
                SafeCode := '';
        if SafeCode <> '' then
            Response.Add('providerErrorCode', SafeCode);
        if AccountClass <> '' then begin
            Response.Add(AccountClassKeyTok, AccountClass);
            exit;
        end;
        if (HttpStatus >= 400) and not (HttpStatus in [401, 403]) then begin
            ProviderReason := RedactProviderReason(ProviderReason);
            if ProviderReason <> '' then
                Response.Add('providerReason', ProviderReason);
        end;
    end;

    /// <summary>
    /// Reads a failed provider answer: returns the redacted reason, or the account class (ProviderAccountCredit, ProviderRateLimited,
    /// ProviderAccessDenied) as a fixed token when the failure is an account failure. Classification order (Architect ruling 21.12.2026):
    /// 401/403 is access; the provider's own code decides next; for a generic or missing code narrow message patterns decide;
    /// any remaining 429 is a rate limit. ErrorCode returns the sanitised provider code, cleared for a class unless it is allowlisted.
    /// </summary>
    [NonDebuggable]
    procedure ReadProviderFailure(HttpStatus: Integer; ResponseText: Text; var ErrorCode: Text): Text
    var
        AccountClass: Text;
    begin
        ErrorCode := SanitizeProviderErrorCode(ResponseText);
        if HttpStatus < 400 then
            exit('');
        AccountClass := ClassifyAccountFailure(HttpStatus, ErrorCode, ResponseText);
        if AccountClass <> '' then begin
            if not IsAllowedProviderCode(ErrorCode) then
                ErrorCode := '';
            exit(AccountClass);
        end;
        exit(ReadProviderReason(ResponseText));
    end;

    /// <summary>True when the reason is one of the fixed account class tokens, never provider text.</summary>
    procedure IsAccountClass(Reason: Text): Boolean
    begin
        exit(Reason in [AccountClassCreditTok, AccountClassRateTok, AccountClassAccessTok]);
    end;

    local procedure ResolveAccountClass(HttpStatus: Integer; Reason: Text): Text
    begin
        if IsAccountClass(Reason) then
            exit(Reason);
        if HttpStatus in [401, 403] then
            exit(AccountClassAccessTok);
        if HttpStatus = 429 then
            exit(AccountClassRateTok);
        exit('');
    end;

    [NonDebuggable]
    local procedure ClassifyAccountFailure(HttpStatus: Integer; ProviderCode: Text; ResponseText: Text): Text
    var
        Message: Text;
    begin
        if HttpStatus in [401, 403] then
            exit(AccountClassAccessTok);
        if ProviderCode in ['credit_balance_exhausted', 'insufficient_quota', 'billing_not_active', 'billing_hard_limit_reached', 'insufficient_credit', 'insufficient_funds', 'payment_required'] then
            exit(AccountClassCreditTok);
        if ProviderCode in ['permission_error', 'permission_denied', 'insufficient_permissions', 'invalid_api_key', 'authentication_error', 'access_denied', 'model_not_available', 'unsupported_country_region_territory'] then
            exit(AccountClassAccessTok);
        if ProviderCode in ['rate_limit_exceeded', 'rate_limit_error', 'rate_limited', 'too_many_requests', 'resource_exhausted', 'requests_limit_exceeded'] then
            exit(AccountClassRateTok);
        if HttpStatus in [400 .. 499] then begin
            Message := LowerCase(ReadRawProviderMessage(ResponseText));
            if Message <> '' then begin
                if Message.Contains('credit balance is too low') or Message.Contains('insufficient_quota') or Message.Contains('exceeded your current quota')
                    or Message.Contains('purchase credits') or Message.Contains('insufficient credit')
                    or (Message.Contains('billing') and (Message.Contains('not active') or Message.Contains('inactive') or Message.Contains('hard limit') or Message.Contains('disabled')))
                then
                    exit(AccountClassCreditTok);
                if Message.Contains('does not have access to') or Message.Contains('do not have access to') or Message.Contains('not available to your account') or Message.Contains('not allowed to use') then
                    exit(AccountClassAccessTok);
            end;
        end;
        if HttpStatus = 402 then
            exit(AccountClassCreditTok);
        if HttpStatus = 429 then
            exit(AccountClassRateTok);
        exit('');
    end;

    local procedure IsAllowedProviderCode(Code: Text): Boolean
    begin
        exit(Code in ['credit_balance_exhausted', 'insufficient_quota', 'billing_not_active', 'billing_hard_limit_reached', 'insufficient_credit', 'insufficient_funds', 'payment_required',
                      'permission_error', 'permission_denied', 'insufficient_permissions', 'invalid_api_key', 'authentication_error', 'access_denied', 'model_not_available', 'unsupported_country_region_territory',
                      'rate_limit_exceeded', 'rate_limit_error', 'rate_limited', 'too_many_requests', 'resource_exhausted', 'requests_limit_exceeded', 'invalid_request_error']);
    end;

    [NonDebuggable]
    local procedure ReadRawProviderMessage(ResponseText: Text): Text
    var
        Root: JsonObject;
        ErrorToken: JsonToken;
        MessageToken: JsonToken;
    begin
        if (ResponseText = '') or (StrLen(ResponseText) > 65536) then
            exit('');
        if not Root.ReadFrom(ResponseText) then
            exit('');
        if Root.Get('error', ErrorToken) then
            if ErrorToken.IsObject() then begin
                if ErrorToken.AsObject().Get('message', MessageToken) then
                    exit(JsonValueText(MessageToken));
            end else
                exit(JsonValueText(ErrorToken));
        if Root.Get('message', MessageToken) then
            exit(JsonValueText(MessageToken));
    end;

    /// <summary>True when a BuildPromptError response is a credit or billing failure of the provider account (#215).</summary>
    procedure IsAccountCreditFailure(Response: JsonObject): Boolean
    begin
        if not Response.Contains(AccountClassKeyTok) then
            exit(false);
        exit(Response.GetText(AccountClassKeyTok) = AccountClassCreditTok);
    end;

    /// <summary>The text LLM.Prompt.* answers with when the account of this provider has no credit, without a model name.</summary>
    procedure GetAccountCreditText(ProviderName: Text) MessageText: Text
    var
        ErrorCode: Enum "Bifrost Error Code ori";
        NextStep: Text;
    begin
        BuildAccountFailure(AccountClassCreditTok, ProviderName, '', ErrorCode, MessageText, NextStep);
    end;

    /// <summary>What to do when Allow HttpClient Requests is off for this app.</summary>
    procedure GetHttpBlockedNextStep(): Text
    begin
        exit(PromptBlockedNextStepTxt);
    end;

    /// <summary>What to check on the language model card when the provider refuses a request for no more specific reason.</summary>
    procedure GetPromptSetupNextStep(): Text
    begin
        exit(PromptSetupNextStepTxt);
    end;

    local procedure BuildAccountFailure(AccountClass: Text; ProviderName: Text; ModelName: Text; var ErrorCode: Enum "Bifrost Error Code ori"; var MessageText: Text; var NextStep: Text)
    var
        ModelText: Text;
    begin
        if IsKnownModelLiteral(ModelName) then
            ModelText := StrSubstNo(NamedModelTxt, ModelName)
        else
            ModelText := ConfiguredModelTxt;
        if not IsProviderCaption(ProviderName) then
            ProviderName := ProviderFallbackTxt;
        case AccountClass of
            AccountClassCreditTok:
                begin
                    ErrorCode := "Bifrost Error Code ori"::PreconditionFailed;
                    MessageText := StrSubstNo(AccountCreditErr, ProviderName, ModelText);
                    NextStep := AccountCreditNextStepTxt;
                end;
            AccountClassRateTok:
                begin
                    ErrorCode := "Bifrost Error Code ori"::Retryable;
                    MessageText := StrSubstNo(AccountRateErr, ProviderName, ModelText);
                    NextStep := AccountRateNextStepTxt;
                end;
            else begin
                ErrorCode := "Bifrost Error Code ori"::PermissionDenied;
                MessageText := StrSubstNo(AccountAccessErr, ProviderName, ModelText);
                NextStep := AccountAccessNextStepTxt;
            end;
        end;
    end;

    /// <summary>
    /// #221: the chat shows the error text as it is. For an account failure (credit, rate limit, access) it is replaced by
    /// the text LLM.Prompt.* answers with, naming the provider and model of the language model. Any other answer is returned unchanged.
    /// The text is in the user's Bifrost language; without one it is in the session language, which is always restored.
    /// </summary>
    internal procedure ApplyAccountFailureText(ChatResult: Text; BifrostLanguageModel: Record "Bifrost Language Model ori"): Text
    var
        Resolver: Codeunit "LangModel Resolver ori";
        ResultObject: JsonObject;
        ClassToken: JsonToken;
        ErrorCode: Enum "Bifrost Error Code ori";
        AccountClass: Text;
        MessageText: Text;
        NextStep: Text;
        SessionLanguageId: Integer;
        UserLanguageId: Integer;
    begin
        if not ResultObject.ReadFrom(ChatResult) then
            exit(ChatResult);
        if not (ResultObject.Contains('error') and ResultObject.Get(AccountClassKeyTok, ClassToken)) then
            exit(ChatResult);
        AccountClass := JsonValueText(ClassToken);
        if not IsAccountClass(AccountClass) then
            exit(ChatResult);
        SessionLanguageId := GlobalLanguage();
        // Without a user interface this runs inside a message, and Foundation has already set the language of the request.
        if GuiAllowed() then
            UserLanguageId := Resolver.ResolveLanguageId();
        if UserLanguageId <> 0 then
            GlobalLanguage(UserLanguageId);
        BuildAccountFailure(AccountClass, Format(BifrostLanguageModel."Chat Provider"), BifrostLanguageModel.Model, ErrorCode, MessageText, NextStep);
        GlobalLanguage(SessionLanguageId);
        ResultObject.Replace('error', MessageText);
        ResultObject.WriteTo(ChatResult);
        exit(ChatResult);
    end;

    /// <summary>True for the caption of a registered chat provider; these are app-controlled and may hold parentheses.</summary>
    local procedure IsProviderCaption(Value: Text): Boolean
    var
        Ordinal: Integer;
    begin
        foreach Ordinal in Enum::"Bifrost LangModel Prov. ori".Ordinals() do
            if Format(Enum::"Bifrost LangModel Prov. ori".FromInteger(Ordinal)) = Value then
                exit(true);
        exit(false);
    end;

    /// <summary>A model is named only when it is one of these app-known public model ids; any other configured value becomes "the configured model".</summary>
    local procedure IsKnownModelLiteral(Value: Text): Boolean
    begin
        exit(Value in ['claude-sonnet-4-6', 'claude-opus-4-6', 'claude-haiku-4-5',
                       'gemini-flash-latest', 'gemini-2.5-flash', 'gemini-2.5-pro',
                       'gpt-4o', 'gpt-4o-mini', 'gpt-4.1', 'gpt-4.1-mini', 'gpt-5', 'gpt-5-mini',
                       'grok-3', 'grok-4']);
    end;

    /// <summary>Answers a prompt failure; an account failure names the provider and model of the language model.</summary>
    procedure RespondPromptError(var Argument: Record "Message Argument ori"; Response: JsonObject; BifrostLanguageModel: Record "Bifrost Language Model ori")
    begin
        RespondPromptError(Argument, Response, Format(BifrostLanguageModel."Chat Provider"), BifrostLanguageModel.Model);
    end;

    procedure RespondPromptError(var Argument: Record "Message Argument ori"; Response: JsonObject)
    begin
        RespondPromptError(Argument, Response, '', '');
    end;

    /// <summary>Returns a coded, localized prompt failure without reflecting provider-controlled text.</summary>
    procedure RespondPromptError(var Argument: Record "Message Argument ori"; Response: JsonObject; ProviderName: Text; ModelName: Text)
    var
        AccountClass: Text;
        ClassToken: JsonToken;
        ResponseJson: JsonObject;
        ErrorCode: Enum "Bifrost Error Code ori";
        MessageText: Text;
        NextStep: Text;
        HttpStatus: Integer;
        HttpBlocked: Boolean;
        ProviderErrorCode: Text;
        ReceivedMime: Text;
        ReceivedText: Text;
        ParameterName: Text;
        ProviderReason: Text;
        ReasonToken: JsonToken;
        StageToken: JsonToken;
        FromUpload: Boolean;
        FromResponses: Boolean;
    begin
        if IsSafeFileContentRefusal(Response, ParameterName, ReceivedText, ErrorCode) then begin
            if ErrorCode = "Bifrost Error Code ori"::InvalidParameter then
                if Response.GetText('refusalKind') = NotBase64KindTok then
                    Argument.RespondWithError(ErrorCode, NotBase64Err, ParameterName, ReceivedText, NotBase64ExpectedTxt, NotBase64NextStepTxt)
                else
                    Argument.RespondWithError(ErrorCode, WrongTypeErr, ParameterName, ReceivedText, WrongTypeExpectedTxt, WrongTypeNextStepTxt);
            exit;
        end;
        if IsSafeTotalOversizeRefusal(Response, ReceivedText) then begin
            Argument.RespondWithError("Bifrost Error Code ori"::InvalidParameter, StrSubstNo(TotalOversizeErr, ReceivedText, Response.GetText('capBytes')), FilesParameterTok, ReceivedText, StrSubstNo(TotalOversizeExpectedTxt, Response.GetText('capBytes')), TotalOversizeNextStepTxt);
            exit;
        end;
        if IsSafeOversizeRefusal(Response) then begin
            Argument.RespondWithError("Bifrost Error Code ori"::InvalidParameter, OversizeFileErr, FileParameterTok, '', OversizeFileExpectedTxt, OversizeFileNextStepTxt);
            exit;
        end;
        if IsSafeRefusalKind(Response, UnsupportedAttachmentKindTok) then begin
            ReceivedText := Response.GetText('received');
            Argument.RespondWithError("Bifrost Error Code ori"::InvalidParameter, StrSubstNo(UnsupportedAttachmentErr, Response.GetText('provider'), Response.GetText('fileName'), ReceivedText), FileParameterName(Response.GetInteger('fileIndex'), Response.GetInteger('fileCount')), ReceivedText, UnsupportedAttachmentExpectedTxt, UnsupportedAttachmentNextStepTxt);
            exit;
        end;
        if IsSafeImageRefusal(Response, ReceivedMime) then begin
            Argument.RespondWithError("Bifrost Error Code ori"::InvalidParameter, UnsupportedImageErr, 'mimeType', ReceivedMime, UnsupportedImageExpectedTxt, UnsupportedImageNextStepTxt);
            exit;
        end;
        if RespondCopilotFailure(Argument, Response) then
            exit;
        HttpStatus := -1;
        if not TryReadPromptFailure(Response, HttpStatus, HttpBlocked, ProviderErrorCode) then begin
            ClearLastError();
            HttpStatus := -1;
            HttpBlocked := false;
            ProviderErrorCode := '';
        end;
        GetPromptFailure(HttpStatus, HttpBlocked, ErrorCode, MessageText, NextStep);
        if Response.Get(AccountClassKeyTok, ClassToken) then
            AccountClass := JsonValueText(ClassToken);
        if not IsAccountClass(AccountClass) then
            AccountClass := '';
        if (AccountClass = '') and not HttpBlocked then
            AccountClass := ResolveAccountClass(HttpStatus, '');
        if AccountClass <> '' then begin
            BuildAccountFailure(AccountClass, ProviderName, ModelName, ErrorCode, MessageText, NextStep);
            Argument.RespondWithError(ErrorCode, MessageText, ProviderParameterTok, DelChr(Format(HttpStatus, 0, 9) + ' ' + ProviderErrorCode, '>', ' '), PromptAnswerExpectedTxt, NextStep);
            // providerReason carries the class (Architect ruling 21.12.2026); the top-level code stays an existing enum value.
            if ResponseJson.ReadFrom(Argument.GetResponseText()) then begin
                if ResponseJson.Contains(ProviderReasonKeyTok) then
                    ResponseJson.Replace(ProviderReasonKeyTok, AccountClass)
                else
                    ResponseJson.Add(ProviderReasonKeyTok, AccountClass);
                Argument.SetResponseJson(ResponseJson);
            end;
            exit;
        end;
        FromUpload := Response.Get('providerStage', StageToken) and (JsonValueText(StageToken) = UploadStageTok);
        FromResponses := Response.Get('providerStage', StageToken) and (JsonValueText(StageToken) = ResponsesStageTok);
        if (HttpStatus >= 100) and (HttpStatus <= 599) then begin
            ParameterName := ProviderParameterTok;
            ReceivedText := Format(HttpStatus, 0, 9);
            if ProviderErrorCode <> '' then
                ReceivedText += ' ' + ProviderErrorCode;
        end;
        if FromUpload then begin
            ParameterName := ProviderParameterTok;
            if ReceivedText = '' then
                ReceivedText := UploadStageReceivedTxt
            else
                ReceivedText := UploadStageReceivedTxt + ' ' + ReceivedText;
        end;
        if FromResponses then begin
            ParameterName := ProviderParameterTok;
            if ReceivedText = '' then
                ReceivedText := ResponsesStageReceivedTxt
            else
                ReceivedText := ResponsesStageReceivedTxt + ' ' + ReceivedText;
        end;
        if (HttpStatus >= 400) and not (HttpStatus in [401, 403]) then
            if Response.Get('providerReason', ReasonToken) or Response.Get('chatProviderReason', ReasonToken) then begin
                ProviderReason := RedactProviderReason(JsonValueText(ReasonToken));
                if ProviderReason <> '' then
                    MessageText := StrSubstNo(PromptReasonTxt, MessageText, ProviderReason);
            end;
        Argument.RespondWithError(ErrorCode, MessageText, ParameterName, ReceivedText, PromptAnswerExpectedTxt, NextStep);
    end;

    /// <summary>Adds the same safe error labels used by prompt execution to its public contract.</summary>
    procedure AddPromptErrors(var Errors: JsonArray)
    var
        ContractMgt: Codeunit "Msg Contract Mgt ori";
    begin
        Errors.Add(ContractMgt.ErrorEntry("Bifrost Error Code ori"::Retryable, PromptRetryErr, PromptRetryWhenTxt, PromptRetryNextStepTxt));
        Errors.Add(ContractMgt.ErrorEntry("Bifrost Error Code ori"::PreconditionFailed, HttpClientBlockedMsg, PromptBlockedWhenTxt, PromptBlockedNextStepTxt));
        Errors.Add(ContractMgt.ErrorEntry("Bifrost Error Code ori"::PreconditionFailed, PromptProviderErr, PromptProviderWhenTxt, PromptSetupNextStepTxt));
        Errors.Add(ContractMgt.ErrorEntry("Bifrost Error Code ori"::PreconditionFailed, StrSubstNo(AccountCreditErr, '<provider>', '<model>'), AccountCreditWhenTxt, AccountCreditNextStepTxt));
        Errors.Add(ContractMgt.ErrorEntry("Bifrost Error Code ori"::Retryable, StrSubstNo(AccountRateErr, '<provider>', '<model>'), AccountRateWhenTxt, AccountRateNextStepTxt));
        Errors.Add(ContractMgt.ErrorEntry("Bifrost Error Code ori"::PermissionDenied, StrSubstNo(AccountAccessErr, '<provider>', '<model>'), AccountAccessWhenTxt, AccountAccessNextStepTxt));
        Errors.Add(ContractMgt.ErrorEntry("Bifrost Error Code ori"::InvalidParameter, UnsupportedImageErr, UnsupportedImageWhenTxt, UnsupportedImageNextStepTxt));
        Errors.Add(ContractMgt.ErrorEntry("Bifrost Error Code ori"::InvalidParameter, UnsupportedAttachmentErr, UnsupportedAttachmentWhenTxt, UnsupportedAttachmentNextStepTxt));
        Errors.Add(ContractMgt.ErrorEntry("Bifrost Error Code ori"::InvalidParameter, OversizeFileErr, OversizeFileWhenTxt, OversizeFileNextStepTxt));
        Errors.Add(ContractMgt.ErrorEntry("Bifrost Error Code ori"::InvalidParameter, TotalOversizeErr, TotalOversizeWhenTxt, TotalOversizeNextStepTxt));
        Errors.Add(ContractMgt.ErrorEntry("Bifrost Error Code ori"::InvalidParameter, NotBase64Err, NotBase64WhenTxt, NotBase64NextStepTxt));
        Errors.Add(ContractMgt.ErrorEntry("Bifrost Error Code ori"::InvalidParameter, WrongTypeErr, WrongTypeWhenTxt, WrongTypeNextStepTxt));
        Errors.Add(ContractMgt.ErrorEntry("Bifrost Error Code ori"::InvalidParameter, ImageNotSupportedErr, ImageNotSupportedWhenTxt, ImageNotSupportedNextStepTxt));
    end;

    /// <summary>
    /// Answers a provider failure with the coded image refusal (#135) when the request carried an image and the provider
    /// refused it because the model cannot read images. The error names the language model and suggests other
    /// language models that can take images. Returns false (nothing answered) for any other failure.
    /// </summary>
    procedure RespondImageNotSupported(var Argument: Record "Message Argument ori"; Response: JsonObject; Files: JsonArray; BifrostLanguageModel: Record "Bifrost Language Model ori"): Boolean
    var
        ModelText: Text;
    begin
        if not HasImageFile(Files) then
            exit(false);
        if not IsImageNotSupportedFailure(Response) then
            exit(false);
        ModelText := BifrostLanguageModel.Model;
        if ModelText = '' then
            ModelText := Format(BifrostLanguageModel."Chat Provider");
        Argument.RespondWithError("Bifrost Error Code ori"::InvalidParameter, StrSubstNo(ImageNotSupportedErr, BifrostLanguageModel.Code, ModelText), RoleCodeParamTok, BifrostLanguageModel.Code, ImageNotSupportedExpectedTxt, StrSubstNo(ImageNotSupportedNextStepTxt, GetImageCapableRoleCodes(BifrostLanguageModel.Code)));
        exit(true);
    end;

    /// <summary>True when one of the files sent with the prompt is an image (mimeType image/...).</summary>
    procedure HasImageFile(Files: JsonArray): Boolean
    var
        FileToken: JsonToken;
        MimeToken: JsonToken;
    begin
        foreach FileToken in Files do
            if FileToken.IsObject() then
                if FileToken.AsObject().Get('mimeType', MimeToken) then
                    if LowerCase(JsonValueText(MimeToken)).Trim().StartsWith('image/') then
                        exit(true);
        exit(false);
    end;

    /// <summary>
    /// True when a prompt failure is a provider 4xx whose redacted reason says image, vision or multimodal input is not
    /// supported (for example "Multimodal data provided, but model does not support multimodal requests", or "image_url is
    /// only supported by certain models"). The Ask chat path carries the same facts as chatProviderStatus/chatProviderReason. Only the
    /// redacted diagnostic words are read; authentication, rate-limit and timeout failures never match, and neither does a
    /// refusal of the image itself ("The image is not valid.", "Unsupported image format.").
    /// </summary>
    procedure IsImageNotSupportedFailure(Response: JsonObject): Boolean
    var
        Token: JsonToken;
        HttpStatus: Integer;
        Reason: Text;
    begin
        if IsSafeRefusalKind(Response, UnsupportedImageKindTok) then
            exit(false);
        if not Response.Get('providerStatus', Token) then
            if not Response.Get('chatProviderStatus', Token) then
                exit(false);
        if not Evaluate(HttpStatus, JsonValueText(Token), 9) then
            exit(false);
        if (HttpStatus < 400) or (HttpStatus > 499) or (HttpStatus in [401, 403, 408, 429]) then
            exit(false);
        if not Response.Get('providerReason', Token) then
            if not Response.Get('chatProviderReason', Token) then
                exit(false);
        Reason := ' ' + LowerCase(RedactProviderReason(JsonValueText(Token))) + ' ';
        // A problem with the image itself (not valid, wrong format) is not a model capability refusal.
        if Reason.Contains(' valid ') or Reason.Contains(' format ') then
            exit(false);
        if not (Reason.Contains(' not ') or Reason.Contains(' unsupported ') or Reason.Contains(' cannot ') or Reason.Contains(' only supported by ')) then
            exit(false);
        if Reason.Contains(' multimodal ') or Reason.Contains(' vision ') or Reason.Contains(' only supported by ') then
            exit(true);
        // An image word alone is not enough: the refusal must be about the model.
        if not (Reason.Contains(' image ') or Reason.Contains(' images ') or Reason.Contains(' image_url ') or Reason.Contains(' input_image ')) then
            exit(false);
        exit(Reason.Contains(' model '));
    end;

    /// <summary>
    /// Returns up to three other language model codes whose provider takes images (OpenAI, Azure OpenAI, Anthropic, Google,
    /// xAI), or a provider description when there is none. Custom LLM, Copilot and None are never suggested.
    /// </summary>
    procedure GetImageCapableRoleCodes(ExcludeCode: Code[20]) Result: Text
    var
        Candidate: Record "Bifrost Language Model ori";
        Found: Integer;
    begin
        Candidate.SetFilter("Chat Provider", '%1|%2|%3|%4|%5', Candidate."Chat Provider"::OpenAI, Candidate."Chat Provider"::"Azure OpenAI", Candidate."Chat Provider"::Anthropic, Candidate."Chat Provider"::xAI, Candidate."Chat Provider"::Google);
        if ExcludeCode <> '' then
            Candidate.SetFilter(Code, '<>%1', ExcludeCode);
        if Candidate.ReadPermission() then
            if Candidate.FindSet() then
                repeat
                    if Result <> '' then
                        Result += RoleCodeListSeparatorTok;
                    Result += Candidate.Code;
                    Found += 1;
                until (Candidate.Next() = 0) or (Found >= 3);
        if Result = '' then
            Result := ImageNotSupportedAnyModelTxt;
    end;

    /// <summary>
    /// Adds the coded Copilot provider failures (#132) to a message type contract, with the same labels as execution.
    /// </summary>
    procedure AddCopilotErrors(var Errors: JsonArray)
    var
        ContractMgt: Codeunit "Msg Contract Mgt ori";
    begin
        Errors.Add(ContractMgt.ErrorEntry("Bifrost Error Code ori"::PreconditionFailed, CopilotNotRegisteredErr, CopilotNotRegisteredWhenTxt, CopilotNotRegisteredNextStepTxt));
        Errors.Add(ContractMgt.ErrorEntry("Bifrost Error Code ori"::PreconditionFailed, CopilotNotActiveErr, CopilotNotActiveWhenTxt, CopilotNotActiveNextStepTxt));
        Errors.Add(ContractMgt.ErrorEntry("Bifrost Error Code ori"::PreconditionFailed, CopilotSessionErr, CopilotSessionWhenTxt, CopilotSessionNextStepTxt));
        Errors.Add(ContractMgt.ErrorEntry("Bifrost Error Code ori"::PreconditionFailed, CopilotCallErr, CopilotCallWhenTxt, CopilotCallNextStepTxt));
        Errors.Add(ContractMgt.ErrorEntry("Bifrost Error Code ori"::Retryable, CopilotCallErr, CopilotRetryWhenTxt, CopilotRetryNextStepTxt));
    end;

    /// <summary>
    /// Returns the Copilot blocker kind for a capability and session state, or empty when Copilot can be called.
    /// The capability is checked first, then the session (#132).
    /// </summary>
    procedure GetCopilotBlockerKind(Registered: Boolean; Active: Boolean; SessionToken: Text): Text
    begin
        if not Registered then
            exit(CopilotNotRegisteredKindTok);
        if not Active then
            exit(CopilotNotActiveKindTok);
        if SessionToken <> '' then
            exit(CopilotSessionKindTok);
        exit('');
    end;

    /// <summary>
    /// Returns a fixed session token when Business Central refuses Microsoft-managed Copilot in a session of this
    /// client type (API, OData, SOAP, Management, or any session without a UI), otherwise empty. Mirrors the
    /// System Application Azure OpenAI client-type check so the refusal is coded instead of thrown (#132).
    /// </summary>
    procedure GetCopilotSessionToken(SessionClientType: ClientType; IsGuiAllowed: Boolean): Text
    begin
        case SessionClientType of
            ClientType::Api:
                exit('api');
            ClientType::OData:
                exit('odata');
            ClientType::ODataV4:
                exit('odatav4');
            ClientType::SOAP:
                exit('soap');
            ClientType::Management:
                exit('management');
        end;
        if not IsGuiAllowed then
            exit('background');
        exit('');
    end;

    /// <summary>
    /// Builds a Copilot provider failure. Only fixed tokens, a status and a redacted reason are kept; the message
    /// is a label of this app, never provider text (#132).
    /// </summary>
    procedure BuildCopilotFailure(Kind: Text; SessionToken: Text; StatusCode: Integer; Reason: Text) Response: JsonObject
    begin
        case Kind of
            CopilotNotRegisteredKindTok:
                Response.Add('error', CopilotNotRegisteredErr);
            CopilotNotActiveKindTok:
                Response.Add('error', CopilotNotActiveErr);
            CopilotSessionKindTok:
                Response.Add('error', CopilotSessionErr);
            else begin
                Kind := CopilotCallKindTok;
                Response.Add('error', CopilotCallErr);
            end;
        end;
        Response.Add('copilotFailure', Kind);
        if (Kind = CopilotSessionKindTok) and CopilotSessionTokensTok.Contains('|' + SessionToken + '|') then
            Response.Add('copilotSession', SessionToken);
        if Kind <> CopilotCallKindTok then
            exit;
        if (StatusCode >= 100) and (StatusCode <= 599) then
            Response.Add('providerStatus', StatusCode);
        if not (StatusCode in [401, 403]) then begin
            Reason := RedactProviderReason(Reason);
            if Reason <> '' then
                Response.Add('providerReason', Reason);
        end;
    end;

    local procedure RespondCopilotFailure(var Argument: Record "Message Argument ori"; Response: JsonObject): Boolean
    var
        KindToken: JsonToken;
        Token: JsonToken;
        ErrorCode: Enum "Bifrost Error Code ori";
        Kind: Text;
        SessionToken: Text;
        Reason: Text;
        ReceivedText: Text;
        MessageText: Text;
        NextStep: Text;
        StatusCode: Integer;
    begin
        if not Response.Get('copilotFailure', KindToken) then
            exit(false);
        Kind := JsonValueText(KindToken);
        case Kind of
            CopilotNotRegisteredKindTok:
                Argument.RespondWithError("Bifrost Error Code ori"::PreconditionFailed, CopilotNotRegisteredErr, RoleCodeParameterTok, CopilotReceivedTok, CopilotCapabilityExpectedTxt, CopilotNotRegisteredNextStepTxt);
            CopilotNotActiveKindTok:
                Argument.RespondWithError("Bifrost Error Code ori"::PreconditionFailed, CopilotNotActiveErr, RoleCodeParameterTok, CopilotReceivedTok, CopilotCapabilityExpectedTxt, CopilotNotActiveNextStepTxt);
            CopilotSessionKindTok:
                begin
                    ReceivedText := CopilotReceivedTok;
                    if Response.Get('copilotSession', Token) then begin
                        SessionToken := JsonValueText(Token);
                        if CopilotSessionTokensTok.Contains('|' + SessionToken + '|') then
                            ReceivedText += ' ' + SessionToken;
                    end;
                    Argument.RespondWithError("Bifrost Error Code ori"::PreconditionFailed, CopilotSessionErr, ProviderParameterTok, ReceivedText, CopilotSessionExpectedTxt, CopilotSessionNextStepTxt);
                end;
            CopilotCallKindTok:
                begin
                    StatusCode := -1;
                    if Response.Get('providerStatus', Token) then
                        if Token.IsValue() then
                            if not Token.AsValue().IsNull() then
                                if Evaluate(StatusCode, JsonValueText(Token), 9) then;
                    ErrorCode := "Bifrost Error Code ori"::PreconditionFailed;
                    MessageText := CopilotCallErr;
                    NextStep := CopilotCallNextStepTxt;
                    if StatusCode in [408, 429, 500 .. 599] then begin
                        ErrorCode := "Bifrost Error Code ori"::Retryable;
                        NextStep := CopilotRetryNextStepTxt;
                    end;
                    ReceivedText := CopilotReceivedTok;
                    if (StatusCode >= 100) and (StatusCode <= 599) then
                        ReceivedText += ' ' + Format(StatusCode, 0, 9);
                    if not (StatusCode in [401, 403]) then
                        if Response.Get('providerReason', Token) then begin
                            Reason := RedactProviderReason(JsonValueText(Token));
                            if Reason <> '' then
                                MessageText := StrSubstNo(PromptReasonTxt, MessageText, Reason);
                        end;
                    Argument.RespondWithError(ErrorCode, MessageText, ProviderParameterTok, ReceivedText, PromptAnswerExpectedTxt, NextStep);
                end;
            else
                exit(false);
        end;
        exit(true);
    end;

    /// <summary>Builds the local unsupported-image refusal. No provider call is made for this answer.</summary>
    procedure BuildUnsupportedImageRefusal(MimeType: Text) Response: JsonObject
    begin
        Response.Add('error', UnsupportedImageErr);
        Response.Add('safeRefusal', true);
        Response.Add('refusalKind', UnsupportedImageKindTok);
        Response.Add('received', SanitizeMimeType(MimeType));
    end;

    /// <summary>
    /// Builds the local refusal for an attachment the provider endpoint cannot take (for example a PDF on a text-only
    /// Custom LLM model). The file name and MIME type are reduced to a safe token set. No provider call is made.
    /// </summary>
    procedure BuildUnsupportedAttachmentRefusal(ProviderName: Text; FileIndex: Integer; FileCount: Integer; FileName: Text; MimeType: Text) Response: JsonObject
    begin
        Response.Add('error', StrSubstNo(UnsupportedAttachmentErr, ProviderName, SanitizeFileLabel(FileName), SanitizeMimeType(MimeType)));
        Response.Add('safeRefusal', true);
        Response.Add('refusalKind', UnsupportedAttachmentKindTok);
        Response.Add('provider', ProviderName);
        Response.Add('fileName', SanitizeFileLabel(FileName));
        Response.Add('fileIndex', FileIndex);
        Response.Add('fileCount', FileCount);
        Response.Add('received', SanitizeMimeType(MimeType));
    end;

    local procedure SanitizeFileLabel(FileName: Text): Text
    var
        Index: Integer;
        Character: Char;
        Result: Text;
    begin
        for Index := 1 to StrLen(FileName) do begin
            Character := FileName[Index];
            if IsLatinLetter(Character) or IsDigit(Character) or (Character in ['.', '-', '_']) then
                Result += Character
            else
                Result += '_';
            if StrLen(Result) >= 60 then
                break;
        end;
        if Result = '' then
            exit('attachment');
        exit(Result);
    end;

    /// <summary>Builds the local oversize-file refusal. No provider call is made for this answer.</summary>
    procedure BuildOversizeRefusal() Response: JsonObject
    begin
        Response.Add('error', OversizeFileErr);
        Response.Add('safeRefusal', true);
        Response.Add('refusalKind', OversizeKindTok);
    end;

    /// <summary>Builds the local refusal for file data that is not Base64. No provider call is made for this answer.</summary>
    procedure BuildNotBase64Refusal(FileIndex: Integer; FileCount: Integer) Response: JsonObject
    begin
        Response.Add('error', NotBase64Err);
        Response.Add('safeRefusal', true);
        Response.Add('refusalKind', NotBase64KindTok);
        Response.Add('parameter', FileParameterName(FileIndex, FileCount));
        Response.Add('received', NotBase64ReceivedTok);
    end;

    /// <summary>Builds the local refusal for file content that does not match its declared type. No provider call is made.</summary>
    procedure BuildWrongTypeRefusal(FileIndex: Integer; FileCount: Integer; MimeType: Text) Response: JsonObject
    begin
        Response.Add('error', WrongTypeErr);
        Response.Add('safeRefusal', true);
        Response.Add('refusalKind', WrongTypeKindTok);
        Response.Add('parameter', FileParameterName(FileIndex, FileCount));
        Response.Add('received', StrSubstNo(WrongTypeReceivedTok, SanitizeMimeType(MimeType)));
    end;

    local procedure FileParameterName(FileIndex: Integer; FileCount: Integer): Text
    begin
        if FileCount > 1 then
            exit(StrSubstNo(FileIndexTok, Format(FileIndex, 0, 9)));
        exit(FileParameterTok);
    end;

    local procedure IsSafeFileContentRefusal(Response: JsonObject; var ParameterName: Text; var ReceivedText: Text; var ErrorCode: Enum "Bifrost Error Code ori"): Boolean
    begin
        ParameterName := '';
        ReceivedText := '';
        if not (IsSafeRefusalKind(Response, NotBase64KindTok) or IsSafeRefusalKind(Response, WrongTypeKindTok)) then
            exit(false);
        if Response.Contains('parameter') then
            ParameterName := Response.GetText('parameter');
        if not ((ParameterName = FileParameterTok) or ParameterName.StartsWith('files[')) then
            ParameterName := FileParameterTok;
        if Response.Contains('received') then
            ReceivedText := Response.GetText('received');
        ErrorCode := "Bifrost Error Code ori"::InvalidParameter;
        exit(true);
    end;

    /// <summary>Builds the local total-size refusal. The error names the measured total and the cap. No provider call is made.</summary>
    procedure BuildTotalOversizeRefusal(TotalBytes: BigInteger; CapBytes: BigInteger) Response: JsonObject
    var
        TotalText: Text;
        CapText: Text;
    begin
        TotalText := Format(TotalBytes, 0, 9);
        CapText := Format(CapBytes, 0, 9);
        Response.Add('error', StrSubstNo(TotalOversizeErr, TotalText, CapText));
        Response.Add('safeRefusal', true);
        Response.Add('refusalKind', TotalOversizeKindTok);
        Response.Add('totalBytes', TotalText);
        Response.Add('capBytes', CapText);
    end;

    /// <summary>
    /// Returns a provider error code or type when it is a lowercase identifier.
    /// Provider messages, secrets and prompt text are never copied.
    /// </summary>
    [NonDebuggable]
    procedure SanitizeProviderErrorCode(ResponseText: Text): Text
    var
        Root: JsonObject;
        ErrorToken: JsonToken;
        CodeToken: JsonToken;
        Candidate: Text;
    begin
        if not Root.ReadFrom(ResponseText) then
            exit('');
        if Root.Get('error', ErrorToken) and ErrorToken.IsObject() then
            Candidate := ProviderErrorCodeFromObject(ErrorToken.AsObject());
        if Candidate = '' then
            if Root.Get('code', CodeToken) then
                Candidate := JsonValueText(CodeToken);
        if Candidate = '' then
            if Root.Get('type', CodeToken) then
                Candidate := JsonValueText(CodeToken);
        exit(AcceptProviderCodeToken(Candidate));
    end;

    /// <summary>
    /// Reads a provider code from an error object. A Google status such as INVALID_ARGUMENT is kept as invalid_argument.
    /// A numeric HTTP code and an uppercase token are not copied. Messages are never copied.
    /// </summary>
    [NonDebuggable]
    local procedure ProviderErrorCodeFromObject(ErrorObject: JsonObject): Text
    var
        CodeToken: JsonToken;
        Candidate: Text;
    begin
        if ErrorObject.Get('code', CodeToken) then
            Candidate := AcceptProviderCodeToken(JsonValueText(CodeToken));
        if Candidate = '' then
            if ErrorObject.Get('type', CodeToken) then
                Candidate := AcceptProviderCodeToken(JsonValueText(CodeToken));
        if Candidate = '' then
            if ErrorObject.Get('status', CodeToken) then
                Candidate := AcceptProviderCodeToken(LowerCase(JsonValueText(CodeToken)));
        exit(Candidate);
    end;

    /// <summary>Reads only a JSON provider reason; arbitrary text and other response fields are discarded.</summary>
    [NonDebuggable]
    procedure ReadProviderReason(ResponseText: Text): Text
    var
        Root: JsonObject;
        ErrorToken: JsonToken;
        MessageToken: JsonToken;
    begin
        if not Root.ReadFrom(ResponseText) then
            exit('');
        if Root.Get('error', ErrorToken) then
            if ErrorToken.IsObject() then begin
                if ErrorToken.AsObject().Get('message', MessageToken) then
                    exit(RedactProviderReason(JsonValueText(MessageToken)));
            end else
                exit(RedactProviderReason(JsonValueText(ErrorToken)));
        if Root.Get('message', MessageToken) then
            exit(RedactProviderReason(JsonValueText(MessageToken)));
    end;

    /// <summary>
    /// Fail-closed redaction: keeps a fixed diagnostic vocabulary and protocol field names only.
    /// All other tokens (including names, keys, fragments, URLs and prompt/file content) become [redacted].
    /// Authentication bodies are not passed here by the transport.
    /// </summary>
    [NonDebuggable]
    procedure RedactProviderReason(Reason: Text) Result: Text
    var
        Index: Integer;
        Word: Text;
        Character: Char;
        HasDiagnostic: Boolean;
    begin
        if (Reason = '') or (StrLen(Reason) > 8192) then
            exit('');
        for Index := 1 to StrLen(Reason) + 1 do begin
            Character := ' ';
            if Index <= StrLen(Reason) then
                Character := Reason[Index];
            if IsLatinLetter(Character) or IsDigit(Character) or (Character = '_') or (Character = '-') then
                Word += Format(Character)
            else
                if Word <> '' then begin
                    AppendDiagnosticWord(LowerCase(Word), Result, HasDiagnostic);
                    Word := '';
                end;
            if StrLen(Result) > 300 then
                break;
        end;
        if not HasDiagnostic then
            exit('');
        exit(CopyStr(Result, 1, 300));
    end;

    local procedure AppendDiagnosticWord(Word: Text; var Result: Text; var HasDiagnostic: Boolean)
    var
        VocabularyTok: Label '|a|an|the|is|are|was|be|must|not|only|and|or|for|in|of|to|with|this|that|as|at|by|on|from|cannot|does|do|has|have|please|use|instead|provided|received|valid|invalid|unsupported|supported|unknown|unrecognized|missing|required|expected|allowed|not_allowed|too|large|long|exceeds|maximum|minimum|limit|request|parameter|parameters|field|fields|value|type|format|content|message|messages|input|output|model|file|files|image|document|text|html|json|object|array|string|number|boolean|null|file_data|file_id|purpose|upload|uploaded|multipart|form|form-data|bytes|size|empty|name|extension|mime|encoding|attachment|attachments|file_url|filename|input_file|input_image|input_text|image_url|response_format|max_tokens|max_completion_tokens|max_output_tokens|instructions|tools|tool_choice|function|functions|role|user|system|assistant|store|reasoning_effort|authorized|billing|capability|capabilities|background|session|sessions|service|services|web|api|odata|copilot|microsoft|enabled|configured|authentication|resources|resource|usage|deployment|quota|rate|exceeded|content_filter|filter|policy|redacted|multimodal|vision|images|support|supports|requests|signature|signatures|thinking|redacted_thinking|block|blocks|tool_use|tool_result|tool_use_id|tools|tool|id|ids|input|system|bound|different|conversation|prefix|unchanged|modified|internal|server|error|temporarily|unavailable|overloaded|capacity|upstream|timeout|', Locked = true;
    begin
        if Word in ['invalid', 'unsupported', 'unknown', 'unrecognized', 'missing', 'required', 'expected', 'exceeds', 'cannot', 'not', 'internal', 'unavailable', 'overloaded', 'timeout'] then
            HasDiagnostic := true;
        if not VocabularyTok.Contains('|' + Word + '|') or (Word = 'redacted') then
            Word := '[redacted]';
        if (Word = '[redacted]') and Result.EndsWith(Word) then
            exit;
        if Result <> '' then
            Result += ' ';
        Result += Word;
    end;

    /// <summary>Returns the file id when it can be placed in a URL path, otherwise empty.</summary>
    procedure NormalizeProviderFileId(FileId: Text): Text
    var
        Index: Integer;
        Character: Char;
    begin
        if (StrLen(FileId) < 1) or (StrLen(FileId) > 128) then
            exit('');
        for Index := 1 to StrLen(FileId) do begin
            Character := FileId[Index];
            if not (IsLatinLetter(Character) or IsDigit(Character) or (Character = '_') or (Character = '-')) then
                exit('');
        end;
        exit(FileId);
    end;

    [TryFunction]
    local procedure TryReadPromptFailure(Response: JsonObject; var HttpStatus: Integer; var HttpBlocked: Boolean; var ProviderErrorCode: Text)
    begin
        ProviderErrorCode := '';
        if Response.Contains('providerStatus') then
            HttpStatus := Response.GetInteger('providerStatus')
        else
            if Response.Contains('chatProviderStatus') then
                HttpStatus := Response.GetInteger('chatProviderStatus');
        if Response.Contains('httpBlocked') then
            HttpBlocked := Response.GetBoolean('httpBlocked');
        if Response.Contains('providerErrorCode') then
            ProviderErrorCode := AcceptProviderCodeToken(Response.GetText('providerErrorCode'));
    end;

    local procedure IsSafeImageRefusal(Response: JsonObject; var ReceivedMime: Text): Boolean
    begin
        ReceivedMime := '';
        if not IsSafeRefusalKind(Response, UnsupportedImageKindTok) then
            exit(false);
        if Response.Contains('received') then
            ReceivedMime := SanitizeMimeType(Response.GetText('received'));
        exit(true);
    end;

    local procedure IsSafeOversizeRefusal(Response: JsonObject): Boolean
    begin
        exit(IsSafeRefusalKind(Response, OversizeKindTok));
    end;

    local procedure IsSafeTotalOversizeRefusal(Response: JsonObject; var TotalText: Text): Boolean
    var
        CapText: Text;
    begin
        TotalText := '';
        if not IsSafeRefusalKind(Response, TotalOversizeKindTok) then
            exit(false);
        if not Response.Contains('totalBytes') or not Response.Contains('capBytes') then
            exit(false);
        TotalText := Response.GetText('totalBytes');
        CapText := Response.GetText('capBytes');
        if not IsDecimalDigitText(TotalText) or not IsDecimalDigitText(CapText) then
            exit(false);
        exit(true);
    end;

    local procedure IsDecimalDigitText(Value: Text): Boolean
    begin
        if Value = '' then
            exit(false);
        exit(DelChr(Value, '=', '0123456789') = '');
    end;

    local procedure IsSafeRefusalKind(Response: JsonObject; Kind: Text): Boolean
    begin
        if not Response.Contains('safeRefusal') then
            exit(false);
        if not Response.GetBoolean('safeRefusal') then
            exit(false);
        if not Response.Contains('refusalKind') then
            exit(Kind = UnsupportedImageKindTok);
        exit(Response.GetText('refusalKind') = Kind);
    end;

    local procedure SanitizeMimeType(MimeType: Text): Text
    var
        Normalized: Text;
        Index: Integer;
        Character: Char;
        Result: Text;
    begin
        Normalized := LowerCase(MimeType);
        for Index := 1 to StrLen(Normalized) do begin
            Character := Normalized[Index];
            if not (IsLatinLetter(Character) or IsDigit(Character) or (Character = '/') or (Character = '+') or (Character = '.') or (Character = '-')) then
                exit('image/unsupported');
            Result += Character;
            if StrLen(Result) >= 80 then
                exit(Result);
        end;
        if Result = '' then
            exit('image/unsupported');
        exit(Result);
    end;

    local procedure AcceptProviderCodeToken(Value: Text): Text
    var
        Index: Integer;
        Character: Char;
    begin
        if (StrLen(Value) < 3) or (StrLen(Value) > 64) or (StrPos(Value, '_') = 0) then
            exit('');
        if Value.StartsWith('sk_') or Value.StartsWith('xai') or Value.Contains('bearer') then
            exit('');
        for Index := 1 to StrLen(Value) do begin
            Character := Value[Index];
            if Index = 1 then begin
                if (Character < 'a') or (Character > 'z') then
                    exit('');
            end else
                if not (IsLatinLetter(Character) or IsDigit(Character) or (Character = '_')) then
                    exit('');
            if (Character >= 'A') and (Character <= 'Z') then
                exit('');
        end;
        exit(Value);
    end;

    local procedure JsonValueText(Token: JsonToken): Text
    begin
        if not Token.IsValue() then
            exit('');
        if Token.AsValue().IsNull() then
            exit('');
        exit(Token.AsValue().AsText());
    end;

    local procedure IsLatinLetter(Character: Char): Boolean
    begin
        exit(((Character >= 'a') and (Character <= 'z')) or ((Character >= 'A') and (Character <= 'Z')));
    end;

    local procedure IsDigit(Character: Char): Boolean
    begin
        exit((Character >= '0') and (Character <= '9'));
    end;

    local procedure GetPromptFailure(HttpStatus: Integer; HttpBlocked: Boolean; var ErrorCode: Enum "Bifrost Error Code ori"; var MessageText: Text; var NextStep: Text)
    begin
        ErrorCode := "Bifrost Error Code ori"::PreconditionFailed;
        MessageText := PromptProviderErr;
        NextStep := PromptSetupNextStepTxt;
        if HttpBlocked then begin
            MessageText := HttpClientBlockedMsg;
            NextStep := PromptBlockedNextStepTxt;
            exit;
        end;
        case HttpStatus of
            401, 403:
                MessageText := PromptAuthErr;
            0, 408, 429, 500 .. 599:
                begin
                    ErrorCode := "Bifrost Error Code ori"::Retryable;
                    MessageText := PromptRetryErr;
                    NextStep := PromptRetryNextStepTxt;
                end;
        end;
    end;

    /// <summary>
    /// Fills a chat argument from a language model: endpoint, model, timeout, token limits and API key.
    /// Shared by LLM.Prompt.Complete and LLM.Prompt.Ask so both build the provider call the same way.
    /// </summary>
    [NonDebuggable]
    procedure BuildModelChatArgument(var BifrostLanguageModel: Record "Bifrost Language Model ori"; var TempChatArg: Record "Bifrost Chat Argument ori" temporary)
    var
        LangModelSecrets: Codeunit "LangModel Secrets ori";
        ApiKeyValue: SecretText;
    begin
        TempChatArg.Init();
        TempChatArg."Language Model SystemId" := BifrostLanguageModel.SystemId;
        TempChatArg."Base URL" := BifrostLanguageModel."Base URL";
        TempChatArg.Model := BifrostLanguageModel.Model;
        TempChatArg."Chat Path" := BifrostLanguageModel."Chat Path";
        TempChatArg."Models Path" := BifrostLanguageModel."Models Path";
        TempChatArg."Timeout Ms" := BifrostLanguageModel."Timeout Seconds" * 1000;
        TempChatArg."Max Tokens" := BifrostLanguageModel."Max Tokens";
        TempChatArg."Context Tokens" := BifrostLanguageModel.GetContextTokens();
        if LangModelSecrets.TryGetApiKey(BifrostLanguageModel.Code, ApiKeyValue) then
            TempChatArg.SetApiKey(ApiKeyValue);
    end;

    /// <summary>
    /// Returns whether the current user may view, set or clear the shared (service) API key.
    /// </summary>
    procedure HasServiceKeyPermission(): Boolean
    var
        ChatSvcGate: Record "Chat Svc Gate ori";
    begin
        exit(ChatSvcGate.WritePermission());
    end;

    /// <summary>
    /// Resolves the base URL for endpoint joins, trimming surrounding whitespace and trailing slashes.
    /// A blank or whitespace-only argument falls back to the provider default; stored values are unchanged.
    /// </summary>
    procedure GetBaseUrl(var Argument: Record "Bifrost Chat Argument ori" temporary; DefaultUrl: Text): Text
    var
        BaseUrl: Text;
    begin
        BaseUrl := Argument."Base URL".Trim();
        if BaseUrl = '' then
            BaseUrl := DefaultUrl.Trim();
        exit(DelChr(BaseUrl, '>', '/'));
    end;

    /// <summary>
    /// Joins a resolved base URL and endpoint path with one slash, without repeating a terminal v1 segment.
    /// Normalizes only the request URL; configured base and path values are unchanged.
    /// </summary>
    procedure JoinEndpointUrl(BaseUrl: Text; EndpointPath: Text): Text
    var
        ResolvedBaseUrl: Text;
        ResolvedPath: Text;
    begin
        ResolvedBaseUrl := DelChr(BaseUrl.Trim(), '>', '/');
        ResolvedPath := '/' + DelChr(EndpointPath, '<', '/');
        if ResolvedBaseUrl.EndsWith('/v1') then
            if (ResolvedPath = '/v1') or ResolvedPath.StartsWith('/v1/') then
                ResolvedPath := CopyStr(ResolvedPath, 4);
        if ResolvedPath = '' then
            exit(ResolvedBaseUrl);
        ResolvedPath := '/' + DelChr(ResolvedPath, '<', '/');
        exit(ResolvedBaseUrl + ResolvedPath);
    end;

    /// <summary>
    /// Returns the argument's Model, or the provider default when blank.
    /// </summary>
    procedure GetModel(var Argument: Record "Bifrost Chat Argument ori" temporary; DefaultModel: Text): Text
    begin
        if Argument.Model <> '' then
            exit(Argument.Model);
        exit(DefaultModel);
    end;

    /// <summary>
    /// Returns the argument's timeout in milliseconds, or the provider default when zero.
    /// </summary>
    procedure GetTimeoutMs(var Argument: Record "Bifrost Chat Argument ori" temporary; DefaultMs: Integer): Integer
    begin
        if Argument."Timeout Ms" > 0 then
            exit(Argument."Timeout Ms");
        exit(DefaultMs);
    end;

    /// <summary>
    /// Returns the argument's max tokens, or the provider default when zero.
    /// </summary>
    procedure GetMaxTokens(var Argument: Record "Bifrost Chat Argument ori" temporary; DefaultMaxTokens: Integer): Integer
    begin
        if Argument."Max Tokens" > 0 then
            exit(Argument."Max Tokens");
        exit(DefaultMaxTokens);
    end;

    /// <summary>
    /// Returns whether the argument carries an API key and a resolvable Base URL.
    /// </summary>
    [NonDebuggable]
    procedure IsConfigured(var Argument: Record "Bifrost Chat Argument ori" temporary; DefaultBaseUrl: Text): Boolean
    begin
        if not Argument.HasApiKey() then
            exit(false);
        exit(GetBaseUrl(Argument, DefaultBaseUrl) <> '');
    end;

    /// <summary>
    /// Parses OpenAI-format token usage from a response JSON string.
    /// </summary>
    procedure ParseTokenUsage(ResponseJson: Text; var InputTokens: Integer; var OutputTokens: Integer)
    var
        ResponseObject: JsonObject;
        UsageToken: JsonToken;
        UsageObject: JsonObject;
        PromptToken: JsonToken;
        CompletionToken: JsonToken;
    begin
        InputTokens := 0;
        OutputTokens := 0;
        if not ResponseObject.ReadFrom(ResponseJson) then
            exit;
        if not ResponseObject.Get('usage', UsageToken) then
            exit;
        if not UsageToken.IsObject() then
            exit;
        UsageObject := UsageToken.AsObject();
        if UsageObject.Get('prompt_tokens', PromptToken) then
            InputTokens := PromptToken.AsValue().AsInteger();
        if UsageObject.Get('completion_tokens', CompletionToken) then
            OutputTokens := CompletionToken.AsValue().AsInteger();
        // #181: the Responses API names the counts input_tokens and output_tokens.
        if InputTokens = 0 then
            if UsageObject.Get('input_tokens', PromptToken) then
                InputTokens := PromptToken.AsValue().AsInteger();
        if OutputTokens = 0 then
            if UsageObject.Get('output_tokens', CompletionToken) then
                OutputTokens := CompletionToken.AsValue().AsInteger();
    end;

    /// <summary>
    /// Raises an error if HttpClient is not allowed in this environment.
    /// </summary>
    procedure EnsureHttpClientAllowed()
    begin
        if not CanSendHttpRequests() then
            Error(HttpClientBlockedMsg);
    end;

    /// <summary>Returns whether the environment permits outgoing provider requests.</summary>
    procedure CanSendHttpRequests(): Boolean
    var
        Handled: Boolean;
        Allowed: Boolean;
    begin
        OnCheckHttpClientAllowed(Handled, Allowed);
        if Handled then
            exit(Allowed);
        exit(true);
    end;

    [IntegrationEvent(false, false)]
    local procedure OnCheckHttpClientAllowed(var Handled: Boolean; var Allowed: Boolean)
    begin
    end;

    /// <summary>
    /// If the payload contains a files array, converts the last user message
    /// from plain text to a multi-modal content array (OpenAI chat format).
    /// Ask keeps this path. LLM.Prompt.Complete uses AttachCompletionFilesToMessages,
    /// which does not send a non-PDF type as a file part.
    /// </summary>
    procedure AttachFilesToMessages(PayloadObject: JsonObject; var Messages: JsonArray)
    begin
        AttachFilesToMessagesInternal(PayloadObject, Messages, false);
    end;

    /// <summary>
    /// Chat-completions parts for LLM.Prompt.Complete on OpenAI, Azure OpenAI and Custom LLM.
    /// OpenAI chat completions accept only application/pdf as a file part, so every other
    /// non-image type is a text content part (file name and decoded text) and never a file part.
    /// </summary>
    procedure AttachCompletionFilesToMessages(PayloadObject: JsonObject; var Messages: JsonArray)
    begin
        AttachFilesToMessagesInternal(PayloadObject, Messages, true);
    end;

    local procedure AttachFilesToMessagesInternal(PayloadObject: JsonObject; var Messages: JsonArray; InlineNonPdf: Boolean)
    var
        FilesToken: JsonToken;
        FilesArray: JsonArray;
        FileToken: JsonToken;
        ContentArray: JsonArray;
        TextBlock: JsonObject;
        FileBlock: JsonObject;
        LastToken: JsonToken;
        LastMessage: JsonObject;
        NewMessage: JsonObject;
        UserText: Text;
        LastIndex: Integer;
    begin
        if not PayloadObject.Get('files', FilesToken) then
            exit;
        if not FilesToken.IsArray() then
            exit;
        FilesArray := FilesToken.AsArray();
        if FilesArray.Count() = 0 then
            exit;

        LastIndex := Messages.Count() - 1;
        if LastIndex < 0 then
            exit;
        Messages.Get(LastIndex, LastToken);
        if not LastToken.IsObject() then
            exit;
        LastMessage := LastToken.AsObject();

        UserText := GetJsonTextInternal(LastMessage, 'content');
        TextBlock.Add('type', 'text');
        TextBlock.Add('text', UserText);
        ContentArray.Add(TextBlock);

        foreach FileToken in FilesArray do
            if FileToken.IsObject() then begin
                FileBlock := BuildOpenAIFileBlock(FileToken.AsObject(), InlineNonPdf);
                ContentArray.Add(FileBlock);
                Clear(FileBlock);
            end;

        // Replace the last message — JsonArray.Get returns a copy, not a reference
        Messages.RemoveAt(LastIndex);
        NewMessage.Add('role', 'user');
        NewMessage.Add('content', ContentArray);
        Messages.Add(NewMessage);
    end;

    local procedure BuildOpenAIFileBlock(FileObj: JsonObject; InlineNonPdf: Boolean) Block: JsonObject
    var
        FileHandling: Codeunit "LangModel File Handling ori";
        Base64Convert: Codeunit "Base64 Convert";
        DataUriTok: Label 'data:%1;base64,%2', Locked = true;
        InlineTextTxt: Label 'Attached file %1:', Locked = true;
        ImageUrl: JsonObject;
        FileContent: JsonObject;
        MimeType: Text;
        SentMime: Text;
        DataUri: Text;
        NewLine: Text[2];
    begin
        MimeType := GetJsonTextInternal(FileObj, 'mimeType');
        // Ask keeps the historical chat-completions part. Complete normalises and refuses a non-PDF file part.
        if InlineNonPdf then
            SentMime := FileHandling.NormalizeMimeType(MimeType)
        else
            SentMime := MimeType;
        DataUri := StrSubstNo(DataUriTok, SentMime, GetJsonTextInternal(FileObj, 'data'));

        if InlineNonPdf and FileHandling.IsInlineImageMime(SentMime) then begin
            ImageUrl.Add('url', DataUri);
            Block.Add('type', 'image_url');
            Block.Add('image_url', ImageUrl);
        end else
            if (not InlineNonPdf) and MimeType.StartsWith('image/') then begin
                ImageUrl.Add('url', DataUri);
                Block.Add('type', 'image_url');
                Block.Add('image_url', ImageUrl);
            end else
                if InlineNonPdf and (SentMime <> 'application/pdf') then begin
                    NewLine[1] := 13;
                    NewLine[2] := 10;
                    Block.Add('type', 'text');
                    Block.Add('text', StrSubstNo(InlineTextTxt, GetJsonTextInternal(FileObj, 'fileName')) + NewLine + Base64Convert.FromBase64(GetJsonTextInternal(FileObj, 'data')));
                end else begin
                    FileContent.Add('filename', GetJsonTextInternal(FileObj, 'fileName'));
                    FileContent.Add('file_data', DataUri);
                    Block.Add('type', 'file');
                    Block.Add('file', FileContent);
                end;
    end;

    local procedure GetJsonTextInternal(JObject: JsonObject; PropertyName: Text): Text
    var
        JToken: JsonToken;
    begin
        if JObject.Get(PropertyName, JToken) then
            if JToken.IsValue() then
                exit(JToken.AsValue().AsText());
    end;
}
