SET NOCOUNT ON;

DECLARE @LeadNo NVARCHAR(100) = N'LD-00072055';
DECLARE @PromotionName NVARCHAR(200) = N'Aggregator-NSTL-Equity Release';
DECLARE @RuleName NVARCHAR(200) = N'Aggregator Equity Release promotion selection';

SELECT
    DB_NAME() AS CurrentDatabase,
    @LeadNo AS LeadNo,
    @PromotionName AS PromotionName;

SELECT
    ProcedureInfo.modify_date AS ProcedureModified,
    LEN(ModuleInfo.definition) AS ProcedureDefinitionCharacters,
    CASE WHEN CHARINDEX(N'NCHAR(8209)', ModuleInfo.definition) > 0 THEN 1 ELSE 0 END AS HasHyphenNormalization,
    ModuleInfo.definition AS ProcedureDefinition
FROM (SELECT OBJECT_ID(N'dbo.Proc_Lead_Promotion_Validate', N'P') AS ProcedureObjectId) AS TargetProcedure
LEFT JOIN sys.objects AS ProcedureInfo
    ON ProcedureInfo.object_id = TargetProcedure.ProcedureObjectId
LEFT JOIN sys.sql_modules AS ModuleInfo
    ON ModuleInfo.object_id = TargetProcedure.ProcedureObjectId;

SELECT
    LeadDetails.lead_no AS LeadNo,
    LeadDetails.Lead_Source_OF_Submission AS SourceOfSubmission,
    LEN(CONVERT(NVARCHAR(4000), LeadDetails.Lead_Source_OF_Submission)) AS SourceCharacterCount,
    DATALENGTH(CONVERT(NVARCHAR(4000), LeadDetails.Lead_Source_OF_Submission)) AS SourceByteCount,
    sys.fn_varbintohexstr(CONVERT(VARBINARY(8000), CONVERT(NVARCHAR(4000), LeadDetails.Lead_Source_OF_Submission))) AS SourceHex,
    LeadFinance.lead_no AS FinanceLeadNo,
    LeadFinance.Lead_Product AS Product,
    LEN(CONVERT(NVARCHAR(4000), LeadFinance.Lead_Product)) AS ProductCharacterCount,
    DATALENGTH(CONVERT(NVARCHAR(4000), LeadFinance.Lead_Product)) AS ProductByteCount,
    sys.fn_varbintohexstr(CONVERT(VARBINARY(8000), CONVERT(NVARCHAR(4000), LeadFinance.Lead_Product))) AS ProductHex
FROM dbo.lead_details AS LeadDetails
LEFT JOIN dbo.LEAD_DETAILS_FINANCE AS LeadFinance
    ON CONVERT(NVARCHAR(100), LeadFinance.lead_no) = @LeadNo
WHERE CONVERT(NVARCHAR(100), LeadDetails.lead_no) = @LeadNo;

SELECT
    RuleId,
    RuleName,
    IsEnabled,
    ErrorMessage
FROM dbo.Lead_Promotion_Validation_Rule
ORDER BY RuleId;

SELECT
    R.RuleId,
    R.RuleName,
    C.ConditionId,
    C.ConditionGroup,
    C.ConditionSequence,
    C.SourceSchema,
    C.SourceTable,
    C.LeadKeyColumn,
    C.SourceField,
    C.ExpectedValue,
    LEN(C.ExpectedValue) AS ExpectedCharacterCount,
    DATALENGTH(C.ExpectedValue) AS ExpectedByteCount,
    sys.fn_varbintohexstr(CONVERT(VARBINARY(8000), C.ExpectedValue)) AS ExpectedHex
FROM dbo.Lead_Promotion_Validation_Rule AS R
LEFT JOIN dbo.Lead_Promotion_Validation_Condition AS C
    ON C.RuleId = R.RuleId
WHERE R.RuleName = @RuleName
ORDER BY C.ConditionGroup, C.ConditionSequence, C.ConditionId;

SELECT
    R.RuleId,
    R.RuleName,
    A.PromotionName AS ConfiguredPromotionName,
    @PromotionName AS SelectedPromotionName,
    CASE
        WHEN REPLACE(REPLACE(REPLACE(REPLACE(LTRIM(RTRIM(A.PromotionName)),
            NCHAR(8209), N'-'), NCHAR(8211), N'-'), NCHAR(8212), N'-'), N' - ', N'-')
           = REPLACE(REPLACE(REPLACE(REPLACE(LTRIM(RTRIM(@PromotionName)),
            NCHAR(8209), N'-'), NCHAR(8211), N'-'), NCHAR(8212), N'-'), N' - ', N'-')
        THEN 1 ELSE 0
    END AS PromotionMatchesValidatorComparison
FROM dbo.Lead_Promotion_Validation_Rule AS R
LEFT JOIN dbo.Lead_Promotion_Validation_Allowed AS A
    ON A.RuleId = R.RuleId
WHERE R.RuleName = @RuleName
ORDER BY A.PromotionName;

DECLARE @SourceExpected NVARCHAR(4000);
DECLARE @ProductExpected NVARCHAR(4000);
DECLARE @SourceMatched BIT = 0;
DECLARE @ProductMatched BIT = 0;

SELECT @SourceExpected = C.ExpectedValue
FROM dbo.Lead_Promotion_Validation_Rule AS R
INNER JOIN dbo.Lead_Promotion_Validation_Condition AS C
    ON C.RuleId = R.RuleId
WHERE R.RuleName = @RuleName
  AND C.SourceSchema = N'dbo'
  AND C.SourceTable = N'lead_details'
  AND C.LeadKeyColumn = N'lead_no'
  AND C.SourceField = N'Lead_Source_OF_Submission';

SELECT @ProductExpected = C.ExpectedValue
FROM dbo.Lead_Promotion_Validation_Rule AS R
INNER JOIN dbo.Lead_Promotion_Validation_Condition AS C
    ON C.RuleId = R.RuleId
WHERE R.RuleName = @RuleName
  AND C.SourceSchema = N'dbo'
  AND C.SourceTable = N'LEAD_DETAILS_FINANCE'
  AND C.LeadKeyColumn = N'lead_no'
  AND C.SourceField = N'Lead_Product';

EXEC sys.sp_executesql
    N'SELECT @Matched=CASE WHEN EXISTS (SELECT 1 FROM dbo.lead_details
      WHERE CONVERT(NVARCHAR(100),[lead_no])=@LeadNo
        AND UPPER(LTRIM(RTRIM(CONVERT(NVARCHAR(4000),[Lead_Source_OF_Submission]))))
          =UPPER(LTRIM(RTRIM(@ExpectedValue)))) THEN 1 ELSE 0 END;',
    N'@LeadNo NVARCHAR(100),@ExpectedValue NVARCHAR(4000),@Matched BIT OUTPUT',
    @LeadNo=@LeadNo,@ExpectedValue=@SourceExpected,@Matched=@SourceMatched OUTPUT;

EXEC sys.sp_executesql
    N'SELECT @Matched=CASE WHEN EXISTS (SELECT 1 FROM dbo.LEAD_DETAILS_FINANCE
      WHERE CONVERT(NVARCHAR(100),[lead_no])=@LeadNo
        AND UPPER(LTRIM(RTRIM(CONVERT(NVARCHAR(4000),[Lead_Product]))))
          =UPPER(LTRIM(RTRIM(@ExpectedValue)))) THEN 1 ELSE 0 END;',
    N'@LeadNo NVARCHAR(100),@ExpectedValue NVARCHAR(4000),@Matched BIT OUTPUT',
    @LeadNo=@LeadNo,@ExpectedValue=@ProductExpected,@Matched=@ProductMatched OUTPUT;

SELECT
    @SourceExpected AS ConfiguredSourceExpected,
    @SourceMatched AS SourceConditionMatches,
    @ProductExpected AS ConfiguredProductExpected,
    @ProductMatched AS ProductConditionMatches,
    CASE WHEN @SourceMatched = 1 AND @ProductMatched = 1 THEN 1 ELSE 0 END AS AllConditionsMatch;

EXEC dbo.Proc_Lead_Promotion_Validate
    @LeadNo = @LeadNo,
    @PromotionName = @PromotionName;
