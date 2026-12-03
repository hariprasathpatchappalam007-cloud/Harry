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
        @ExpectedValue NVARCHAR(4000),@Sql NVARCHAR(MAX),@RowMatched BIT,
        @AllowedPromotions NVARCHAR(MAX),@SelectedPromotion NVARCHAR(200),
        @SelectedPromotionAllowed BIT;
    SET @SelectedPromotion=REPLACE(REPLACE(REPLACE(REPLACE(LTRIM(RTRIM(ISNULL(@PromotionName,N''))),
        NCHAR(8209),N'-'),NCHAR(8211),N'-'),NCHAR(8212),N'-'),N' - ',N'-');

    DECLARE RuleCursor CURSOR LOCAL FAST_FORWARD FOR
        SELECT RuleId,RuleName,ErrorMessage
        FROM dbo.Lead_Promotion_Validation_Rule
        WHERE IsEnabled=1
        ORDER BY RuleId;
    DECLARE GroupCursor CURSOR LOCAL FAST_FORWARD FOR
        SELECT DISTINCT ConditionGroup
        FROM dbo.Lead_Promotion_Validation_Condition
        WHERE RuleId=@RuleId
        ORDER BY ConditionGroup;
    DECLARE ConditionCursor CURSOR LOCAL FAST_FORWARD FOR
        SELECT ConditionSequence,MIN(SourceSchema),MIN(SourceTable),
            MIN(LeadKeyColumn),MIN(SourceField)
        FROM dbo.Lead_Promotion_Validation_Condition
        WHERE RuleId=@RuleId AND ConditionGroup=@GroupNumber
        GROUP BY ConditionSequence
        ORDER BY ConditionSequence;
    DECLARE ExpectedValueCursor CURSOR LOCAL FAST_FORWARD FOR
        SELECT ExpectedValue
        FROM dbo.Lead_Promotion_Validation_Condition
        WHERE RuleId=@RuleId AND ConditionGroup=@GroupNumber
          AND ConditionSequence=@ConditionSequence
        ORDER BY ConditionId;

    OPEN RuleCursor;
    FETCH NEXT FROM RuleCursor INTO @RuleId,@RuleName,@ErrorMessage;
    WHILE @@FETCH_STATUS=0
    BEGIN
        SET @RuleMatched=0;
        OPEN GroupCursor;
        FETCH NEXT FROM GroupCursor INTO @GroupNumber;
        WHILE @@FETCH_STATUS=0 AND @RuleMatched=0
        BEGIN
            SET @GroupMatched=1;
            OPEN ConditionCursor;
            FETCH NEXT FROM ConditionCursor INTO @ConditionSequence,@SourceSchema,
                @SourceTable,@LeadKeyColumn,@SourceField;
            WHILE @@FETCH_STATUS=0 AND @GroupMatched=1
            BEGIN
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
                    CLOSE ConditionCursor;
                    CLOSE GroupCursor;
                    CLOSE RuleCursor;
                    DEALLOCATE ExpectedValueCursor;
                    DEALLOCATE ConditionCursor;
                    DEALLOCATE GroupCursor;
                    DEALLOCATE RuleCursor;
                    SELECT CONVERT(BIT,0) AS IsValid,CONVERT(INT,51001) AS ErrorCode,
                        CONVERT(NVARCHAR(2000),N'Promotion validation configuration has inconsistent fields or references a missing table or column.') AS ErrorMessage;
                    RETURN;
                END;

                SET @ConditionMatched=0;
                OPEN ExpectedValueCursor;
                FETCH NEXT FROM ExpectedValueCursor INTO @ExpectedValue;
                WHILE @@FETCH_STATUS=0 AND @ConditionMatched=0
                BEGIN
                    SET @Sql=N'SELECT @Matched=CASE WHEN EXISTS (SELECT 1 FROM '
                        +QUOTENAME(@SourceSchema)+N'.'+QUOTENAME(@SourceTable)
                        +N' WHERE CONVERT(NVARCHAR(100),'+QUOTENAME(@LeadKeyColumn)+N')=@LeadNo'
                        +N' AND UPPER(LTRIM(RTRIM(CONVERT(NVARCHAR(4000),'+QUOTENAME(@SourceField)
                        +N')))) = UPPER(LTRIM(RTRIM(@ExpectedValue))) ) THEN 1 ELSE 0 END;';
                    SET @RowMatched=0;
                    EXEC sys.sp_executesql @Sql,
                        N'@LeadNo NVARCHAR(100),@ExpectedValue NVARCHAR(4000),@Matched BIT OUTPUT',
                        @LeadNo=@LeadNo,@ExpectedValue=@ExpectedValue,@Matched=@RowMatched OUTPUT;
                    IF @RowMatched=1 SET @ConditionMatched=1;
                    FETCH NEXT FROM ExpectedValueCursor INTO @ExpectedValue;
                END;
                CLOSE ExpectedValueCursor;
                IF @ConditionMatched=0 SET @GroupMatched=0;
                FETCH NEXT FROM ConditionCursor INTO @ConditionSequence,@SourceSchema,
                    @SourceTable,@LeadKeyColumn,@SourceField;
            END;
            CLOSE ConditionCursor;
            IF @GroupMatched=1 SET @RuleMatched=1;
            FETCH NEXT FROM GroupCursor INTO @GroupNumber;
        END;
        CLOSE GroupCursor;

        SET @SelectedPromotionAllowed=0;
        IF EXISTS
        (
            SELECT 1
            FROM dbo.Lead_Promotion_Validation_Allowed Allowed
            WHERE Allowed.RuleId=@RuleId
              AND REPLACE(REPLACE(REPLACE(REPLACE(LTRIM(RTRIM(Allowed.PromotionName)),
                    NCHAR(8209),N'-'),NCHAR(8211),N'-'),NCHAR(8212),N'-'),N' - ',N'-')
                  =@SelectedPromotion
        )
            SET @SelectedPromotionAllowed=1;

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
            CLOSE RuleCursor;
            DEALLOCATE ExpectedValueCursor;
            DEALLOCATE ConditionCursor;
            DEALLOCATE GroupCursor;
            DEALLOCATE RuleCursor;
            SELECT CONVERT(BIT,0) AS IsValid,CONVERT(INT,51002) AS ErrorCode,
                CONVERT(NVARCHAR(2000),ISNULL(NULLIF(@ErrorMessage,N''),
                    N'The selected promotion is not valid for this lead context.')
                    +CASE WHEN NULLIF(@AllowedPromotions,N'') IS NULL THEN N''
                        ELSE N' Allowed promotions: '+@AllowedPromotions+N'.' END) AS ErrorMessage;
            RETURN;
        END;

        FETCH NEXT FROM RuleCursor INTO @RuleId,@RuleName,@ErrorMessage;
    END;
    CLOSE RuleCursor;
    DEALLOCATE ExpectedValueCursor;
    DEALLOCATE ConditionCursor;
    DEALLOCATE GroupCursor;
    DEALLOCATE RuleCursor;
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
