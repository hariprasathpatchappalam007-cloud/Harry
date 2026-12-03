ALTER PROCEDURE dbo.Proc_Lead_Promotion_Validate
    @LeadNo NVARCHAR(100),
    @PromotionName NVARCHAR(200)
WITH EXECUTE AS OWNER
AS
BEGIN
    SET NOCOUNT ON;
    IF NULLIF(LTRIM(RTRIM(@LeadNo)),N'') IS NULL
    BEGIN
        SELECT CONVERT(BIT,0) AS IsValid,CONVERT(INT,51000) AS ErrorCode,
            CONVERT(NVARCHAR(2000),N'A lead number is required for promotion validation.') AS ErrorMessage;
        RETURN;
    END;

    DECLARE
        @RuleId INT,@RuleName NVARCHAR(200),@ErrorMessage NVARCHAR(1000),
        @RuleMatched BIT,@GroupNumber INT,@GroupMatched BIT,
        @ConditionSequence INT,@SourceSchema SYSNAME,@SourceTable SYSNAME,
        @LeadKeyColumn SYSNAME,@SourceField SYSNAME,@ConditionMatched BIT,
        @ExpectedValue NVARCHAR(4000),@ExpectedToken NVARCHAR(4000),
        @ExpectedRemainder NVARCHAR(4000),@ExpectedSeparator INT,
        @ExpectedHasDelimiter BIT,@Sql NVARCHAR(MAX),@RowMatched BIT,
        @AllowedPromotions NVARCHAR(MAX),@SelectedPromotion NVARCHAR(200),
        @SelectedPromotionAllowed BIT,@ConditionId INT,
        @LastRuleId INT,@LastGroupNumber INT,@LastConditionSequence INT,@LastConditionId INT,
        @RulePass INT;
    DECLARE @ValidationRules TABLE
    (
        RuleId INT NOT NULL PRIMARY KEY,
        RuleName NVARCHAR(200) NOT NULL,
        ErrorMessage NVARCHAR(1000) NOT NULL,
        SelectedPromotionAllowed BIT NOT NULL,
        ValidationOrder INT NOT NULL
    );
    SET @SelectedPromotion=REPLACE(REPLACE(REPLACE(REPLACE(LTRIM(RTRIM(ISNULL(@PromotionName,N''))),
        NCHAR(8209),N'-'),NCHAR(8211),N'-'),NCHAR(8212),N'-'),N' - ',N'-');

    INSERT @ValidationRules(RuleId,RuleName,ErrorMessage,SelectedPromotionAllowed,ValidationOrder)
    SELECT Candidate.RuleId,Candidate.RuleName,Candidate.ErrorMessage,
        Candidate.SelectedPromotionAllowed,
        CASE WHEN Candidate.SelectedPromotionAllowed=1 THEN 0 ELSE 1 END
    FROM
    (
        SELECT ValidationRuleRow.RuleId,ValidationRuleRow.RuleName,ValidationRuleRow.ErrorMessage,
            CONVERT(BIT,CASE WHEN EXISTS
            (
                SELECT 1
                FROM dbo.Lead_Promotion_Validation_Allowed Allowed
                WHERE Allowed.RuleId=ValidationRuleRow.RuleId
                  AND REPLACE(REPLACE(REPLACE(REPLACE(LTRIM(RTRIM(Allowed.PromotionName)),
                        NCHAR(8209),N'-'),NCHAR(8211),N'-'),NCHAR(8212),N'-'),N' - ',N'-')
                      =@SelectedPromotion
            ) THEN 1 ELSE 0 END) AS SelectedPromotionAllowed
        FROM dbo.Lead_Promotion_Validation_Rule ValidationRuleRow
        WHERE ValidationRuleRow.IsEnabled=1
    ) Candidate;

    SET @RulePass=0;
    WHILE @RulePass<=1
    BEGIN
        SET @LastRuleId=NULL;
        SELECT @RuleId=MIN(RuleId)
        FROM @ValidationRules
        WHERE ValidationOrder=@RulePass
          AND (@LastRuleId IS NULL OR RuleId>@LastRuleId);
        WHILE @RuleId IS NOT NULL
        BEGIN
            SELECT @RuleName=RuleName,@ErrorMessage=ErrorMessage,
                @SelectedPromotionAllowed=SelectedPromotionAllowed
            FROM @ValidationRules
            WHERE RuleId=@RuleId;
            SET @RuleMatched=0;

            SET @LastGroupNumber=NULL;
            SELECT @GroupNumber=MIN(ConditionGroup)
            FROM dbo.Lead_Promotion_Validation_Condition
            WHERE RuleId=@RuleId
              AND (@LastGroupNumber IS NULL OR ConditionGroup>@LastGroupNumber);
            WHILE @GroupNumber IS NOT NULL AND @RuleMatched=0
            BEGIN
                SET @GroupMatched=1;

                SET @LastConditionSequence=NULL;
                SELECT @ConditionSequence=MIN(ConditionSequence)
                FROM dbo.Lead_Promotion_Validation_Condition
                WHERE RuleId=@RuleId AND ConditionGroup=@GroupNumber
                  AND (@LastConditionSequence IS NULL OR ConditionSequence>@LastConditionSequence);
                WHILE @ConditionSequence IS NOT NULL AND @GroupMatched=1
                BEGIN
                    SELECT @SourceSchema=MIN(SourceSchema),@SourceTable=MIN(SourceTable),
                        @LeadKeyColumn=MIN(LeadKeyColumn),@SourceField=MIN(SourceField)
                    FROM dbo.Lead_Promotion_Validation_Condition
                    WHERE RuleId=@RuleId AND ConditionGroup=@GroupNumber
                      AND ConditionSequence=@ConditionSequence;

                    IF OBJECT_ID(QUOTENAME(@SourceSchema)+N'.'+QUOTENAME(@SourceTable),N'U') IS NULL
                       OR NOT EXISTS
                       (
                           SELECT 1 FROM sys.columns ColumnInfo
                           INNER JOIN sys.objects TableInfo ON TableInfo.object_id=ColumnInfo.object_id
                           INNER JOIN sys.schemas SchemaInfo ON SchemaInfo.schema_id=TableInfo.schema_id
                           WHERE SchemaInfo.name=@SourceSchema AND TableInfo.name=@SourceTable
                             AND ColumnInfo.name=@LeadKeyColumn
                       )
                       OR NOT EXISTS
                       (
                           SELECT 1 FROM sys.columns ColumnInfo
                           INNER JOIN sys.objects TableInfo ON TableInfo.object_id=ColumnInfo.object_id
                           INNER JOIN sys.schemas SchemaInfo ON SchemaInfo.schema_id=TableInfo.schema_id
                           WHERE SchemaInfo.name=@SourceSchema AND TableInfo.name=@SourceTable
                             AND ColumnInfo.name=@SourceField
                       )
                       OR EXISTS
                       (
                           SELECT 1
                           FROM dbo.Lead_Promotion_Validation_Condition
                           WHERE RuleId=@RuleId AND ConditionGroup=@GroupNumber
                             AND ConditionSequence=@ConditionSequence
                             AND (SourceSchema<>@SourceSchema OR SourceTable<>@SourceTable
                                  OR LeadKeyColumn<>@LeadKeyColumn OR SourceField<>@SourceField)
                       )
                    BEGIN
                        SELECT CONVERT(BIT,0) AS IsValid,CONVERT(INT,51001) AS ErrorCode,
                            CONVERT(NVARCHAR(2000),N'Promotion validation configuration has inconsistent fields or references a missing table or column.') AS ErrorMessage;
                        RETURN;
                    END;

                    SET @ConditionMatched=0;
                    SET @LastConditionId=NULL;
                    SELECT @ConditionId=MIN(ConditionId)
                    FROM dbo.Lead_Promotion_Validation_Condition
                    WHERE RuleId=@RuleId AND ConditionGroup=@GroupNumber
                      AND ConditionSequence=@ConditionSequence
                      AND (@LastConditionId IS NULL OR ConditionId>@LastConditionId);
                    WHILE @ConditionId IS NOT NULL AND @ConditionMatched=0
                    BEGIN
                        SELECT @ExpectedValue=ExpectedValue
                        FROM dbo.Lead_Promotion_Validation_Condition
                        WHERE ConditionId=@ConditionId;

                        SET @ExpectedRemainder=@ExpectedValue;
                        SET @ExpectedHasDelimiter=CASE WHEN CHARINDEX(N'~',@ExpectedValue)>0 THEN 1 ELSE 0 END;
                        WHILE @ExpectedRemainder IS NOT NULL AND @ConditionMatched=0
                        BEGIN
                            SET @ExpectedSeparator=CHARINDEX(N'~',@ExpectedRemainder);
                            IF @ExpectedSeparator>0
                            BEGIN
                                SET @ExpectedToken=LTRIM(RTRIM(SUBSTRING(@ExpectedRemainder,1,@ExpectedSeparator-1)));
                                SET @ExpectedRemainder=SUBSTRING(@ExpectedRemainder,@ExpectedSeparator+1,4000);
                            END
                            ELSE
                            BEGIN
                                SET @ExpectedToken=LTRIM(RTRIM(@ExpectedRemainder));
                                SET @ExpectedRemainder=NULL;
                            END;

                            IF @ExpectedHasDelimiter=0 OR @ExpectedToken<>N''
                            BEGIN
                                SET @Sql=N'SELECT @Matched=CASE WHEN EXISTS (SELECT 1 FROM '
                                    +QUOTENAME(@SourceSchema)+N'.'+QUOTENAME(@SourceTable)
                                    +N' WHERE CONVERT(NVARCHAR(100),'+QUOTENAME(@LeadKeyColumn)+N')=@LeadNo'
                                    +N' AND UPPER(LTRIM(RTRIM(CONVERT(NVARCHAR(4000),'+QUOTENAME(@SourceField)
                                    +N')))) = UPPER(LTRIM(RTRIM(@ExpectedValue))) ) THEN 1 ELSE 0 END;';
                                SET @RowMatched=0;
                                EXEC sys.sp_executesql @Sql,
                                    N'@LeadNo NVARCHAR(100),@ExpectedValue NVARCHAR(4000),@Matched BIT OUTPUT',
                                    @LeadNo=@LeadNo,@ExpectedValue=@ExpectedToken,@Matched=@RowMatched OUTPUT;
                                IF @RowMatched=1 SET @ConditionMatched=1;
                            END;
                        END;
                        SET @LastConditionId=@ConditionId;
                        SELECT @ConditionId=MIN(ConditionId)
                        FROM dbo.Lead_Promotion_Validation_Condition
                        WHERE RuleId=@RuleId AND ConditionGroup=@GroupNumber
                          AND ConditionSequence=@ConditionSequence
                          AND ConditionId>@LastConditionId;
                    END;
                    IF @ConditionMatched=0 SET @GroupMatched=0;

                    SET @LastConditionSequence=@ConditionSequence;
                    SELECT @ConditionSequence=MIN(ConditionSequence)
                    FROM dbo.Lead_Promotion_Validation_Condition
                    WHERE RuleId=@RuleId AND ConditionGroup=@GroupNumber
                      AND ConditionSequence>@LastConditionSequence;
                END;
                IF @GroupMatched=1 SET @RuleMatched=1;

                SET @LastGroupNumber=@GroupNumber;
                SELECT @GroupNumber=MIN(ConditionGroup)
                FROM dbo.Lead_Promotion_Validation_Condition
                WHERE RuleId=@RuleId AND ConditionGroup>@LastGroupNumber;
            END;

            IF @RuleMatched<>@SelectedPromotionAllowed
            BEGIN
                SET @AllowedPromotions=NULL;
                SELECT @AllowedPromotions=STUFF
                (
                    (SELECT N', '+Allowed.PromotionName
                     FROM dbo.Lead_Promotion_Validation_Allowed Allowed
                     WHERE Allowed.RuleId=@RuleId
                     ORDER BY Allowed.PromotionName
                     FOR XML PATH(''),TYPE).value('.','NVARCHAR(MAX)'),
                    1,2,N''
                );
                SELECT CONVERT(BIT,0) AS IsValid,CONVERT(INT,51002) AS ErrorCode,
                    CONVERT(NVARCHAR(2000),ISNULL(NULLIF(@ErrorMessage,N''),
                        N'The selected promotion is not valid for this lead context.')
                        +CASE WHEN @SelectedPromotionAllowed=1
                                   OR NULLIF(@AllowedPromotions,N'') IS NULL THEN N''
                            ELSE N' Allowed promotions: '+@AllowedPromotions+N'.' END) AS ErrorMessage;
                RETURN;
            END;

            SET @LastRuleId=@RuleId;
            SELECT @RuleId=MIN(RuleId)
            FROM @ValidationRules
            WHERE ValidationOrder=@RulePass AND RuleId>@LastRuleId;
        END;
        SET @RulePass=@RulePass+1;
    END;
END;
GO

UPDATE dbo.Lead_Promotion_Validation_Rule
SET ErrorMessage=N'The Aggregator Equity Release promotions require Source of Submission = Aggregator and Product = Equity Release.'
WHERE RuleName=N'Aggregator Equity Release promotion selection';
GO

BEGIN TRY
    BEGIN TRANSACTION;
    DECLARE @ValidationRuleId INT;
    SELECT @ValidationRuleId=RuleId
    FROM dbo.Lead_Promotion_Validation_Rule WITH(UPDLOCK,HOLDLOCK)
    WHERE RuleName=N'Aggregator Equity Release promotion selection';
    IF @ValidationRuleId IS NULL
    BEGIN
        RAISERROR('The Aggregator Equity Release validation rule is missing. Deploy the promotion seed first.',16,1);
    END;

    DELETE dbo.Lead_Promotion_Validation_Condition WHERE RuleId=@ValidationRuleId;
    DELETE dbo.Lead_Promotion_Validation_Allowed WHERE RuleId=@ValidationRuleId;
    INSERT dbo.Lead_Promotion_Validation_Condition
        (RuleId,ConditionGroup,ConditionSequence,SourceSchema,SourceTable,
         LeadKeyColumn,SourceField,ExpectedValue)
    VALUES
        (@ValidationRuleId,1,1,N'dbo',N'lead_details',N'lead_no',N'Lead_Source_OF_Submission',N'Aggregator'),
        (@ValidationRuleId,1,2,N'dbo',N'LEAD_DETAILS_FINANCE',N'lead_no',N'Lead_Product',N'Equity Release');
    INSERT dbo.Lead_Promotion_Validation_Allowed(RuleId,PromotionName)
    VALUES
        (@ValidationRuleId,N'Aggregator-NSTL-Equity Release'),
        (@ValidationRuleId,N'Aggregator-Equity Release-Standard'),
        (@ValidationRuleId,N'Aggregator-STL-Equity Release');
    UPDATE ValidationCondition
    SET SourceTable=N'LEAD_DETAILS_FINANCE',
        SourceField=N'Lead_Product',
        ExpectedValue=N'SZHP~MBRE'
    FROM dbo.Lead_Promotion_Validation_Condition AS ValidationCondition
    INNER JOIN dbo.Lead_Promotion_Validation_Rule AS ValidationRule
        ON ValidationRule.RuleId=ValidationCondition.RuleId
    WHERE ValidationRule.RuleName=N'GHP Product(s)'
      AND LOWER(ValidationCondition.SourceTable)=N'lead_details_finance'
      AND LOWER(ValidationCondition.SourceField)=N'lead_product'
      AND ValidationCondition.ExpectedValue IN(N'SZHP',N'SZHP~MBRE');
    COMMIT TRANSACTION;
END TRY
BEGIN CATCH
    IF XACT_STATE()<>0 ROLLBACK TRANSACTION;
    DECLARE @ValidationHotfixError NVARCHAR(4000),@ValidationHotfixSeverity INT,@ValidationHotfixState INT;
    SELECT @ValidationHotfixError=ERROR_MESSAGE(),
        @ValidationHotfixSeverity=ERROR_SEVERITY(),@ValidationHotfixState=ERROR_STATE();
    RAISERROR('%s',@ValidationHotfixSeverity,@ValidationHotfixState,@ValidationHotfixError);
    RETURN;
END CATCH;
GO
