USE [LMS_DEV]
GO
SET ANSI_NULLS ON
GO
SET QUOTED_IDENTIFIER ON
GO
SET XACT_ABORT ON
GO

/*
Promotion rates, discounts, and general/residency-specific caps are stored in
dbo.Lead_Promotion_master. Context-driven promotion selection checks are stored
in the three dbo.Lead_Promotion_Validation_* tables below.
Before deployment, back up dbo.LEAD_ARR_FEE_PROMOTION_CONFIG,
dbo.LEAD_ARR_FEE_PROMOTION_RULE, and dbo.LEAD_ARR_FEE_PROMOTION_RULE_FILTER
if their historical data must be retained. This migration removes those obsolete
objects after replacing their application procedures.
*/
IF OBJECT_ID(N'dbo.Lead_Promotion_master',N'U') IS NULL
BEGIN
    RAISERROR('Lead_Promotion_master must exist before deploying this workflow.',16,1);
    RETURN;
END;
IF OBJECT_ID(N'dbo.LEAD_ARR_FEE_MASTER',N'U') IS NULL
BEGIN
    RAISERROR('LEAD_ARR_FEE_MASTER must exist before deploying this workflow.',16,1);
    RETURN;
END;
IF OBJECT_ID(N'dbo.FRM_gnarr',N'U') IS NULL
BEGIN
    RAISERROR('FRM_gnarr is required only for the one-time promotion-key migration.',16,1);
    RETURN;
END;

IF COL_LENGTH(N'dbo.Lead_Promotion_master',N'PromotionDisplayName') IS NULL
    ALTER TABLE dbo.Lead_Promotion_master ADD PromotionDisplayName NVARCHAR(200) NULL;
IF COL_LENGTH(N'dbo.Lead_Promotion_master',N'FEE_APV') IS NULL
    ALTER TABLE dbo.Lead_Promotion_master ADD FEE_APV DECIMAL(20,4) NULL;
IF COL_LENGTH(N'dbo.Lead_Promotion_master',N'FEE_Buyout') IS NULL
    ALTER TABLE dbo.Lead_Promotion_master ADD FEE_Buyout DECIMAL(20,4) NULL;
IF COL_LENGTH(N'dbo.Lead_Promotion_master',N'FEE_Cashout') IS NULL
    ALTER TABLE dbo.Lead_Promotion_master ADD FEE_Cashout DECIMAL(20,4) NULL;
IF COL_LENGTH(N'dbo.Lead_Promotion_master',N'FEE_Equity') IS NULL
    ALTER TABLE dbo.Lead_Promotion_master ADD FEE_Equity DECIMAL(20,4) NULL;
IF COL_LENGTH(N'dbo.Lead_Promotion_master',N'FEE_FV') IS NULL
    ALTER TABLE dbo.Lead_Promotion_master ADD FEE_FV DECIMAL(20,4) NULL;
IF COL_LENGTH(N'dbo.Lead_Promotion_master',N'FEE_MBRE') IS NULL
    ALTER TABLE dbo.Lead_Promotion_master ADD FEE_MBRE DECIMAL(20,4) NULL;
IF COL_LENGTH(N'dbo.Lead_Promotion_master',N'FEE_OPV') IS NULL
    ALTER TABLE dbo.Lead_Promotion_master ADD FEE_OPV DECIMAL(20,4) NULL;
IF COL_LENGTH(N'dbo.Lead_Promotion_master',N'FEE_Topup') IS NULL
    ALTER TABLE dbo.Lead_Promotion_master ADD FEE_Topup DECIMAL(20,4) NULL;
IF COL_LENGTH(N'dbo.Lead_Promotion_master',N'UsePromotionFeeRates') IS NULL
    ALTER TABLE dbo.Lead_Promotion_master ADD UsePromotionFeeRates BIT NOT NULL
        CONSTRAINT DF_Lead_Promotion_master_UsePromotionFeeRates DEFAULT (0) WITH VALUES;
IF COL_LENGTH(N'dbo.Lead_Promotion_master',N'MIN_FEE') IS NULL
    ALTER TABLE dbo.Lead_Promotion_master ADD MIN_FEE DECIMAL(20,2) NULL;
IF COL_LENGTH(N'dbo.Lead_Promotion_master',N'MAX_FEE') IS NULL
    ALTER TABLE dbo.Lead_Promotion_master ADD MAX_FEE DECIMAL(20,2) NULL;
IF COL_LENGTH(N'dbo.Lead_Promotion_master',N'MIN_FEE_RESIDENT') IS NULL
    ALTER TABLE dbo.Lead_Promotion_master ADD MIN_FEE_RESIDENT DECIMAL(20,2) NULL;
IF COL_LENGTH(N'dbo.Lead_Promotion_master',N'MIN_FEE_NON_RESIDENT') IS NULL
    ALTER TABLE dbo.Lead_Promotion_master ADD MIN_FEE_NON_RESIDENT DECIMAL(20,2) NULL;
IF COL_LENGTH(N'dbo.Lead_Promotion_master',N'MAX_FEE_RESIDENT') IS NULL
    ALTER TABLE dbo.Lead_Promotion_master ADD MAX_FEE_RESIDENT DECIMAL(20,2) NULL;
IF COL_LENGTH(N'dbo.Lead_Promotion_master',N'MAX_FEE_NON_RESIDENT') IS NULL
    ALTER TABLE dbo.Lead_Promotion_master ADD MAX_FEE_NON_RESIDENT DECIMAL(20,2) NULL;
IF COL_LENGTH(N'dbo.Lead_Promotion_master',N'UsePromotionFeeLimits') IS NULL
    ALTER TABLE dbo.Lead_Promotion_master ADD UsePromotionFeeLimits BIT NOT NULL
        CONSTRAINT DF_Lead_Promotion_master_UsePromotionFeeLimits DEFAULT (0) WITH VALUES;
IF COL_LENGTH(N'dbo.Lead_Promotion_master',N'SKIP_MASTER_DISCOUNT') IS NULL
    ALTER TABLE dbo.Lead_Promotion_master ADD SKIP_MASTER_DISCOUNT BIT NOT NULL
        CONSTRAINT DF_Lead_Promotion_master_SkipMasterDiscount DEFAULT (0) WITH VALUES;
Go
IF NOT EXISTS (SELECT 1 FROM sys.check_constraints
    WHERE parent_object_id=OBJECT_ID(N'dbo.Lead_Promotion_master')
      AND name=N'CK_Lead_Promotion_master_FeeRates')
    ALTER TABLE dbo.Lead_Promotion_master WITH CHECK ADD CONSTRAINT CK_Lead_Promotion_master_FeeRates CHECK
    (
        (FEE_APV IS NULL OR FEE_APV BETWEEN 0 AND 100) AND
        (FEE_Buyout IS NULL OR FEE_Buyout BETWEEN 0 AND 100) AND
        (FEE_Cashout IS NULL OR FEE_Cashout BETWEEN 0 AND 100) AND
        (FEE_Equity IS NULL OR FEE_Equity BETWEEN 0 AND 100) AND
        (FEE_FV IS NULL OR FEE_FV BETWEEN 0 AND 100) AND
        (FEE_MBRE IS NULL OR FEE_MBRE BETWEEN 0 AND 100) AND
        (FEE_OPV IS NULL OR FEE_OPV BETWEEN 0 AND 100) AND
        (FEE_Topup IS NULL OR FEE_Topup BETWEEN 0 AND 100)
    );
IF NOT EXISTS (SELECT 1 FROM sys.check_constraints
    WHERE parent_object_id=OBJECT_ID(N'dbo.Lead_Promotion_master')
      AND name=N'CK_Lead_Promotion_master_FeeLimits')
    ALTER TABLE dbo.Lead_Promotion_master WITH CHECK ADD CONSTRAINT CK_Lead_Promotion_master_FeeLimits CHECK
    (
        (MIN_FEE IS NULL OR MIN_FEE>=0) AND (MAX_FEE IS NULL OR MAX_FEE>=0)
        AND (MIN_FEE IS NULL OR MAX_FEE IS NULL OR MIN_FEE<=MAX_FEE)
    );
IF NOT EXISTS (SELECT 1 FROM sys.check_constraints
    WHERE parent_object_id=OBJECT_ID(N'dbo.Lead_Promotion_master')
      AND name=N'CK_Lead_Promotion_master_ResidencyFeeCaps')
    ALTER TABLE dbo.Lead_Promotion_master WITH CHECK ADD CONSTRAINT CK_Lead_Promotion_master_ResidencyFeeCaps CHECK
    (
        (MAX_FEE_RESIDENT IS NULL OR MAX_FEE_RESIDENT>=0)
        AND (MAX_FEE_NON_RESIDENT IS NULL OR MAX_FEE_NON_RESIDENT>=0)
    );
IF NOT EXISTS (SELECT 1 FROM sys.check_constraints
    WHERE parent_object_id=OBJECT_ID(N'dbo.Lead_Promotion_master')
      AND name=N'CK_Lead_Promotion_master_ResidencyFeeLimits')
    ALTER TABLE dbo.Lead_Promotion_master WITH CHECK ADD CONSTRAINT CK_Lead_Promotion_master_ResidencyFeeLimits CHECK
    (
        (MIN_FEE_RESIDENT IS NULL OR MIN_FEE_RESIDENT>=0)
        AND (MIN_FEE_NON_RESIDENT IS NULL OR MIN_FEE_NON_RESIDENT>=0)
        AND (MIN_FEE_RESIDENT IS NULL OR MAX_FEE_RESIDENT IS NULL OR MIN_FEE_RESIDENT<=MAX_FEE_RESIDENT)
        AND (MIN_FEE_NON_RESIDENT IS NULL OR MAX_FEE_NON_RESIDENT IS NULL OR MIN_FEE_NON_RESIDENT<=MAX_FEE_NON_RESIDENT)
    );
GO

IF OBJECT_ID(N'dbo.Lead_Promotion_Validation_Rule',N'U') IS NULL
BEGIN
    CREATE TABLE dbo.Lead_Promotion_Validation_Rule
    (
        RuleId INT IDENTITY(1,1) NOT NULL CONSTRAINT PK_Lead_Promotion_Validation_Rule PRIMARY KEY,
        RuleName NVARCHAR(200) NOT NULL CONSTRAINT UQ_Lead_Promotion_Validation_Rule_Name UNIQUE,
        ErrorMessage NVARCHAR(1000) NOT NULL,
        IsEnabled BIT NOT NULL CONSTRAINT DF_Lead_Promotion_Validation_Rule_Enabled DEFAULT(1)
    );
END;
IF OBJECT_ID(N'dbo.Lead_Promotion_Validation_Condition',N'U') IS NULL
BEGIN
    CREATE TABLE dbo.Lead_Promotion_Validation_Condition
    (
        ConditionId INT IDENTITY(1,1) NOT NULL CONSTRAINT PK_Lead_Promotion_Validation_Condition PRIMARY KEY,
        RuleId INT NOT NULL,
        ConditionGroup INT NOT NULL,
        ConditionSequence INT NOT NULL,
        SourceSchema SYSNAME NOT NULL,
        SourceTable SYSNAME NOT NULL,
        LeadKeyColumn SYSNAME NOT NULL,
        SourceField SYSNAME NOT NULL,
        ExpectedValue NVARCHAR(4000) NOT NULL,
        CONSTRAINT FK_Lead_Promotion_Validation_Condition_Rule FOREIGN KEY(RuleId)
            REFERENCES dbo.Lead_Promotion_Validation_Rule(RuleId)
    );
    CREATE INDEX IX_Lead_Promotion_Validation_Condition_Group
        ON dbo.Lead_Promotion_Validation_Condition(RuleId,ConditionGroup,ConditionSequence);
END;
IF OBJECT_ID(N'dbo.Lead_Promotion_Validation_Allowed',N'U') IS NULL
BEGIN
    CREATE TABLE dbo.Lead_Promotion_Validation_Allowed
    (
        RuleId INT NOT NULL,
        PromotionName NVARCHAR(200) NOT NULL,
        CONSTRAINT PK_Lead_Promotion_Validation_Allowed PRIMARY KEY(RuleId,PromotionName),
        CONSTRAINT FK_Lead_Promotion_Validation_Allowed_Rule FOREIGN KEY(RuleId)
            REFERENCES dbo.Lead_Promotion_Validation_Rule(RuleId)
    );
END;
GO

/*
One-time data migration. Existing master values are never overwritten; missing
master rows are initialized inactive with no promotion-specific rates/limits.
The business must approve and configure those values before an imported
promotion is considered ready for use.
*/
BEGIN TRY
    BEGIN TRANSACTION;
    ;WITH SourceRows AS
    (
        SELECT
            LTRIM(RTRIM(CONVERT(NVARCHAR(200),Source.[Value]))) AS PromotionKey,
            COALESCE(NULLIF(LTRIM(RTRIM(CONVERT(NVARCHAR(200),Source.DisplayValue))),N''),
                LTRIM(RTRIM(CONVERT(NVARCHAR(200),Source.[Value])))) AS PromotionDisplayName,
            N'I' AS PromotionStatus,
            REPLACE(REPLACE(REPLACE(REPLACE(LTRIM(RTRIM(CONVERT(NVARCHAR(200),Source.[Value]))),
                NCHAR(8209),N'-'),NCHAR(8211),N'-'),NCHAR(8212),N'-'),N' - ',N'-') AS NormalizedKey,
            ROW_NUMBER() OVER
            (
                PARTITION BY REPLACE(REPLACE(REPLACE(REPLACE(LTRIM(RTRIM(CONVERT(NVARCHAR(200),Source.[Value]))),
                    NCHAR(8209),N'-'),NCHAR(8211),N'-'),NCHAR(8212),N'-'),N' - ',N'-')
                ORDER BY CASE WHEN UPPER(LTRIM(RTRIM(ISNULL(Source.Status,N''))))=N'A' THEN 0 ELSE 1 END,
                    Source.[Value]
            ) AS RowNumber
        FROM dbo.FRM_gnarr Source WITH (UPDLOCK,HOLDLOCK)
        WHERE UPPER(LTRIM(RTRIM(Source.Code)))=N'LEAD_PROMOTION'
          AND NULLIF(LTRIM(RTRIM(CONVERT(NVARCHAR(200),Source.[Value]))),N'') IS NOT NULL
    )
    UPDATE Master
    SET PromotionDisplayName=SourceRows.PromotionDisplayName
    FROM dbo.Lead_Promotion_master Master
    JOIN SourceRows ON SourceRows.NormalizedKey=
        REPLACE(REPLACE(REPLACE(REPLACE(LTRIM(RTRIM(Master.PromotionName)),
            NCHAR(8209),N'-'),NCHAR(8211),N'-'),NCHAR(8212),N'-'),N' - ',N'-')
    WHERE SourceRows.RowNumber=1
      AND NULLIF(LTRIM(RTRIM(Master.PromotionDisplayName)),N'') IS NULL;

    ;WITH SourceRows AS
    (
        SELECT
            LTRIM(RTRIM(CONVERT(NVARCHAR(200),Source.[Value]))) AS PromotionKey,
            COALESCE(NULLIF(LTRIM(RTRIM(CONVERT(NVARCHAR(200),Source.DisplayValue))),N''),
                LTRIM(RTRIM(CONVERT(NVARCHAR(200),Source.[Value])))) AS PromotionDisplayName,
            N'I' AS PromotionStatus,
            REPLACE(REPLACE(REPLACE(REPLACE(LTRIM(RTRIM(CONVERT(NVARCHAR(200),Source.[Value]))),
                NCHAR(8209),N'-'),NCHAR(8211),N'-'),NCHAR(8212),N'-'),N' - ',N'-') AS NormalizedKey,
            ROW_NUMBER() OVER
            (
                PARTITION BY REPLACE(REPLACE(REPLACE(REPLACE(LTRIM(RTRIM(CONVERT(NVARCHAR(200),Source.[Value]))),
                    NCHAR(8209),N'-'),NCHAR(8211),N'-'),NCHAR(8212),N'-'),N' - ',N'-')
                ORDER BY CASE WHEN UPPER(LTRIM(RTRIM(ISNULL(Source.Status,N''))))=N'A' THEN 0 ELSE 1 END,
                    Source.[Value]
            ) AS RowNumber
        FROM dbo.FRM_gnarr Source WITH (UPDLOCK,HOLDLOCK)
        WHERE UPPER(LTRIM(RTRIM(Source.Code)))=N'LEAD_PROMOTION'
          AND NULLIF(LTRIM(RTRIM(CONVERT(NVARCHAR(200),Source.[Value]))),N'') IS NOT NULL
    ),
    MissingRows AS
    (
        SELECT SourceRows.*
        FROM SourceRows
        WHERE SourceRows.RowNumber=1
          AND NOT EXISTS
          (
              SELECT 1 FROM dbo.Lead_Promotion_master Master WITH (UPDLOCK,HOLDLOCK)
              WHERE REPLACE(REPLACE(REPLACE(REPLACE(LTRIM(RTRIM(Master.PromotionName)),
                  NCHAR(8209),N'-'),NCHAR(8211),N'-'),NCHAR(8212),N'-'),N' - ',N'-')
                  =SourceRows.NormalizedKey
          )
    )
    INSERT dbo.Lead_Promotion_master
        (SRNO,PromotionName,PromotionDisplayName,DiscountPerc,StartDate,EndDate,
         Createdby_user,Createdon_date,Status,UsePromotionFeeRates,
         UsePromotionFeeLimits,SKIP_MASTER_DISCOUNT)
    SELECT CurrentMax.MaxSRNO+ROW_NUMBER() OVER(ORDER BY MissingRows.PromotionKey),
        MissingRows.PromotionKey,MissingRows.PromotionDisplayName,0,NULL,NULL,
        N'SYSTEM',GETDATE(),N'I',0,0,0
    FROM MissingRows
    CROSS JOIN
    (
        SELECT ISNULL(MAX(SRNO),0) AS MaxSRNO
        FROM dbo.Lead_Promotion_master WITH (UPDLOCK,HOLDLOCK)
    ) CurrentMax;
    COMMIT TRANSACTION;
END TRY
BEGIN CATCH
    IF XACT_STATE()<>0 ROLLBACK TRANSACTION;
    DECLARE @MigrationError NVARCHAR(4000),@MigrationSeverity INT,@MigrationState INT;
    SELECT @MigrationError=ERROR_MESSAGE(),@MigrationSeverity=ERROR_SEVERITY(),@MigrationState=ERROR_STATE();
    RAISERROR(@MigrationError,@MigrationSeverity,@MigrationState);
    RETURN;
END CATCH;
GO

IF OBJECT_ID(N'dbo.Lead_Fee_Master_Request',N'U') IS NULL
BEGIN
    CREATE TABLE dbo.Lead_Fee_Master_Request
    (
        RequestId BIGINT IDENTITY(1,1) NOT NULL CONSTRAINT PK_Lead_Fee_Master_Request PRIMARY KEY,
        MasterType CHAR(1) NOT NULL CONSTRAINT CK_Lead_Fee_Master_Request_Type CHECK(MasterType IN('P','F')),
        Operation CHAR(1) NOT NULL CONSTRAINT CK_Lead_Fee_Master_Request_Operation CHECK(Operation IN('I','U')),
        MasterKey NVARCHAR(1100) NOT NULL,
        TargetSRNO INT NULL,
        OldProductType NVARCHAR(300) NULL,
        OldProductSubType NVARCHAR(300) NULL,
        OldResidencyType NVARCHAR(200) NULL,
        OldStaff NVARCHAR(200) NULL,
        OldValues XML NULL,
        NewValues XML NOT NULL,
        StatusCode CHAR(1) NOT NULL CONSTRAINT DF_Lead_Fee_Master_Request_Status DEFAULT('P')
            CONSTRAINT CK_Lead_Fee_Master_Request_Status CHECK(StatusCode IN('P','A','R')),
        MakerLoginId NVARCHAR(100) NOT NULL,
        MakerRemarks NVARCHAR(1000) NOT NULL,
        SubmittedOn DATETIME2(0) NOT NULL CONSTRAINT DF_Lead_Fee_Master_Request_Submitted DEFAULT(SYSDATETIME()),
        CheckerLoginId NVARCHAR(100) NULL,
        CheckerRemarks NVARCHAR(1000) NULL,
        CheckedOn DATETIME2(0) NULL,
        AttachmentName NVARCHAR(260) NULL,
        AttachmentType NVARCHAR(150) NULL,
        AttachmentData VARBINARY(MAX) NULL,
        CONSTRAINT CK_Lead_Fee_Master_Request_DistinctUsers
            CHECK(CheckerLoginId IS NULL OR MakerLoginId<>CheckerLoginId)
    );
    CREATE INDEX IX_Lead_Fee_Master_Request_Filter
        ON dbo.Lead_Fee_Master_Request(MasterType,StatusCode,SubmittedOn DESC);
END;
IF EXISTS(SELECT 1 FROM sys.check_constraints
    WHERE parent_object_id=OBJECT_ID(N'dbo.Lead_Fee_Master_Request')
      AND name=N'CK_Lead_Fee_Master_Request_Type')
    ALTER TABLE dbo.Lead_Fee_Master_Request DROP CONSTRAINT CK_Lead_Fee_Master_Request_Type;
ALTER TABLE dbo.Lead_Fee_Master_Request WITH CHECK ADD CONSTRAINT CK_Lead_Fee_Master_Request_Type
    CHECK(MasterType IN('P','F','V'));
IF EXISTS(SELECT 1 FROM sys.check_constraints
    WHERE parent_object_id=OBJECT_ID(N'dbo.Lead_Fee_Master_Request')
      AND name=N'CK_Lead_Fee_Master_Request_Operation')
    ALTER TABLE dbo.Lead_Fee_Master_Request DROP CONSTRAINT CK_Lead_Fee_Master_Request_Operation;
ALTER TABLE dbo.Lead_Fee_Master_Request WITH CHECK ADD CONSTRAINT CK_Lead_Fee_Master_Request_Operation
    CHECK(Operation IN('I','U','C','D'));
GO

IF OBJECT_ID(N'dbo.Lead_Fee_Master_Audit',N'U') IS NULL
BEGIN
    CREATE TABLE dbo.Lead_Fee_Master_Audit
    (
        AuditId BIGINT IDENTITY(1,1) NOT NULL CONSTRAINT PK_Lead_Fee_Master_Audit PRIMARY KEY,
        RequestId BIGINT NOT NULL,
        ActionName VARCHAR(20) NOT NULL,
        ActionBy NVARCHAR(100) NOT NULL,
        ActionOn DATETIME2(0) NOT NULL CONSTRAINT DF_Lead_Fee_Master_Audit_ActionOn DEFAULT(SYSDATETIME()),
        OldValues XML NULL,
        NewValues XML NOT NULL,
        Remarks NVARCHAR(1000) NULL,
        CONSTRAINT FK_Lead_Fee_Master_Audit_Request FOREIGN KEY(RequestId)
            REFERENCES dbo.Lead_Fee_Master_Request(RequestId)
    );
    CREATE INDEX IX_Lead_Fee_Master_Audit_Request ON dbo.Lead_Fee_Master_Audit(RequestId,AuditId);
END;
GO

IF OBJECT_ID(N'dbo.Proc_Lead_Promotion_Validate',N'P') IS NOT NULL
    DROP PROCEDURE dbo.Proc_Lead_Promotion_Validate;
GO
CREATE PROCEDURE dbo.Proc_Lead_Promotion_Validate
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

IF OBJECT_ID(N'dbo.Proc_LeadFeeMaster_GetRows',N'P') IS NOT NULL DROP PROCEDURE dbo.Proc_LeadFeeMaster_GetRows;
GO
CREATE PROCEDURE dbo.Proc_LeadFeeMaster_GetRows
    @MasterType CHAR(1),@Search NVARCHAR(200)=NULL,@PromotionName NVARCHAR(200)=NULL,
    @ProductType NVARCHAR(300)=NULL,@ProductSubType NVARCHAR(300)=NULL,@Status NVARCHAR(10)=NULL,
    @ResidencyType NVARCHAR(200)=NULL,@Staff NVARCHAR(200)=NULL,@FromDate DATE=NULL,@ToDate DATE=NULL
AS
BEGIN
    SET NOCOUNT ON;
    IF @MasterType='P'
    BEGIN
        SELECT SRNO,PromotionName AS PromotionKey,
            COALESCE(NULLIF(PromotionDisplayName,N''),PromotionName) AS PromotionName,
            PromotionName AS MasterPromotionName,DiscountPerc,StartDate,EndDate,Status AS MasterStatus,
            Createdby_user AS MasterCreatedBy,Createdon_date AS MasterCreatedOn,
            UpdatedBy_user AS MasterUpdatedBy,Updatedon_Date AS MasterUpdatedOn,
            FEE_APV,FEE_Buyout,FEE_Cashout,FEE_Equity,FEE_FV,FEE_MBRE,FEE_OPV,FEE_Topup,
            UsePromotionFeeRates,MIN_FEE AS PromotionMinFee,MAX_FEE AS PromotionMaxFee,
            MIN_FEE_RESIDENT AS PromotionMinFeeResident,MIN_FEE_NON_RESIDENT AS PromotionMinFeeNonResident,
            UsePromotionFeeLimits AS UsePromotionMasterFeeLimits,SKIP_MASTER_DISCOUNT AS SkipMasterDiscount,
            Status AS PromotionStatus
        FROM dbo.Lead_Promotion_master AS Promotion
        WHERE (NULLIF(@Search,N'') IS NULL OR Promotion.PromotionName LIKE N'%'+@Search+N'%'
            OR Promotion.PromotionDisplayName LIKE N'%'+@Search+N'%')
          AND (NULLIF(@PromotionName,N'') IS NULL OR Promotion.PromotionName=@PromotionName)
          AND (NULLIF(@Status,N'') IS NULL OR Promotion.Status=@Status)
          AND (@FromDate IS NULL OR Promotion.StartDate>=@FromDate)
          AND (@ToDate IS NULL OR Promotion.StartDate<DATEADD(DAY,1,@ToDate))
        ORDER BY COALESCE(NULLIF(Promotion.PromotionDisplayName,N''),Promotion.PromotionName);
        RETURN;
    END;
    IF @MasterType='F'
    BEGIN
        SELECT PRODUCT_TYPE,Product_SubTYPE,Residency_Type,Staff,FEE_FV,FEE_OPV,FEE_APV,FEE_Buyout,
            FEE_Topup,FEE_Equity,FEE_Cashout,FEE_MBRE,FEE_APP,FEE_ACC,MIN_FEE,MAX_FEE,Status,
            CreatedBy_User,Createdon_Date,Updatedby_User,Updatedon_Date,Is_VAT_Applicable
        FROM dbo.LEAD_ARR_FEE_MASTER
        WHERE (NULLIF(@Search,N'') IS NULL OR PRODUCT_TYPE LIKE N'%'+@Search+N'%'
            OR Product_SubTYPE LIKE N'%'+@Search+N'%')
          AND (NULLIF(@ProductType,N'') IS NULL OR PRODUCT_TYPE=@ProductType)
          AND (NULLIF(@ProductSubType,N'') IS NULL OR Product_SubTYPE=@ProductSubType)
          AND (NULLIF(@Status,N'') IS NULL OR ISNULL(Status,N'')=@Status)
          AND (NULLIF(@ResidencyType,N'') IS NULL OR Residency_Type=@ResidencyType)
          AND (NULLIF(@Staff,N'') IS NULL OR Staff=@Staff)
        ORDER BY PRODUCT_TYPE,Product_SubTYPE,Residency_Type,Staff;
        RETURN;
    END;
    RAISERROR('Select a valid lead fee master.',16,1);
    RETURN;
END;
GO

IF OBJECT_ID(N'dbo.Proc_LeadFeeMaster_GetFilterOptions',N'P') IS NOT NULL DROP PROCEDURE dbo.Proc_LeadFeeMaster_GetFilterOptions;
GO
CREATE PROCEDURE dbo.Proc_LeadFeeMaster_GetFilterOptions @MasterType CHAR(1)
AS
BEGIN
    SET NOCOUNT ON;
    IF @MasterType='P'
    BEGIN
        SELECT COALESCE(NULLIF(PromotionDisplayName,N''),PromotionName) AS PromotionName,
            PromotionName AS PromotionKey
        FROM dbo.Lead_Promotion_master ORDER BY PromotionDisplayName,PromotionName;
        RETURN;
    END;
    IF @MasterType='F'
    BEGIN
        SELECT DISTINCT PRODUCT_TYPE FROM dbo.LEAD_ARR_FEE_MASTER
            WHERE PRODUCT_TYPE IS NOT NULL ORDER BY PRODUCT_TYPE;
        SELECT DISTINCT Product_SubTYPE FROM dbo.LEAD_ARR_FEE_MASTER
            WHERE Product_SubTYPE IS NOT NULL ORDER BY Product_SubTYPE;
        SELECT DISTINCT Residency_Type FROM dbo.LEAD_ARR_FEE_MASTER
            WHERE Residency_Type IS NOT NULL ORDER BY Residency_Type;
        RETURN;
    END;
    RAISERROR('Select a valid lead fee master.',16,1);
    RETURN;
END;
GO

IF OBJECT_ID(N'dbo.Proc_LeadFeeMaster_GetRecord',N'P') IS NOT NULL DROP PROCEDURE dbo.Proc_LeadFeeMaster_GetRecord;
GO
CREATE PROCEDURE dbo.Proc_LeadFeeMaster_GetRecord
    @MasterType CHAR(1),@SRNO INT=NULL,@ProductType NVARCHAR(300)=NULL,
    @ProductSubType NVARCHAR(300)=NULL,@ResidencyType NVARCHAR(200)=NULL,@Staff NVARCHAR(200)=NULL,
    @ConfigPromotionName NVARCHAR(200)=NULL
AS
BEGIN
    SET NOCOUNT ON;
    IF @MasterType='P'
    BEGIN
        SELECT SRNO,PromotionName AS PromotionKey,
            COALESCE(NULLIF(PromotionDisplayName,N''),PromotionName) AS PromotionName,
            PromotionName AS MasterPromotionName,DiscountPerc,StartDate,EndDate,Status AS MasterStatus,
            Createdby_user AS MasterCreatedBy,Createdon_date AS MasterCreatedOn,
            UpdatedBy_user AS MasterUpdatedBy,Updatedon_Date AS MasterUpdatedOn,
            FEE_APV,FEE_Buyout,FEE_Cashout,FEE_Equity,FEE_FV,FEE_MBRE,FEE_OPV,FEE_Topup,
            UsePromotionFeeRates,MIN_FEE AS PromotionMinFee,MAX_FEE AS PromotionMaxFee,
            MIN_FEE_RESIDENT AS PromotionMinFeeResident,MIN_FEE_NON_RESIDENT AS PromotionMinFeeNonResident,
            MAX_FEE_RESIDENT AS PromotionMaxFeeResident,MAX_FEE_NON_RESIDENT AS PromotionMaxFeeNonResident,
            UsePromotionFeeLimits AS UsePromotionMasterFeeLimits,SKIP_MASTER_DISCOUNT AS SkipMasterDiscount,
            Status AS PromotionStatus
        FROM dbo.Lead_Promotion_master
        WHERE (@SRNO IS NOT NULL AND SRNO=@SRNO)
           OR (@SRNO IS NULL AND PromotionName=@ConfigPromotionName);
        RETURN;
    END;
    IF @MasterType='F'
    BEGIN
        SELECT PRODUCT_TYPE,Product_SubTYPE,Residency_Type,Staff,FEE_FV,FEE_OPV,FEE_APV,FEE_Buyout,
            FEE_Topup,FEE_Equity,FEE_Cashout,FEE_MBRE,FEE_APP,FEE_ACC,MIN_FEE,MAX_FEE,Status,
            CreatedBy_User,Createdon_Date,Updatedby_User,Updatedon_Date,Is_VAT_Applicable
        FROM dbo.LEAD_ARR_FEE_MASTER
        WHERE PRODUCT_TYPE=@ProductType AND Product_SubTYPE=@ProductSubType
          AND Residency_Type=@ResidencyType AND Staff=@Staff;
        RETURN;
    END;
    RAISERROR('Select a valid lead fee master.',16,1);
    RETURN;
END;
GO

IF OBJECT_ID(N'dbo.Proc_LeadFeeMaster_GetRequests',N'P') IS NOT NULL DROP PROCEDURE dbo.Proc_LeadFeeMaster_GetRequests;
GO
CREATE PROCEDURE dbo.Proc_LeadFeeMaster_GetRequests
    @MasterType CHAR(1)=NULL,@Status CHAR(1)=NULL,@MakerLoginId NVARCHAR(100)=NULL,
    @FromDate DATE=NULL,@ToDate DATE=NULL
AS
BEGIN
    SET NOCOUNT ON;
    SELECT RequestId,MasterType,Operation,MasterKey,StatusCode,MakerLoginId,MakerRemarks,
        SubmittedOn,CheckerLoginId,CheckerRemarks,CheckedOn,AttachmentName,
        CASE MasterType WHEN 'P' THEN N'Promotion Setup'
            WHEN 'V' THEN N'Promotion Conditions' ELSE N'Arrangement Fee Master' END AS MasterName
    FROM dbo.Lead_Fee_Master_Request
    WHERE (@MasterType IS NULL OR MasterType=@MasterType)
      AND (@Status IS NULL OR StatusCode=@Status)
      AND (NULLIF(@MakerLoginId,N'') IS NULL OR MakerLoginId LIKE N'%'+@MakerLoginId+N'%')
      AND (@FromDate IS NULL OR SubmittedOn>=@FromDate)
      AND (@ToDate IS NULL OR SubmittedOn<DATEADD(DAY,1,@ToDate))
    ORDER BY SubmittedOn DESC,RequestId DESC;
END;
GO

IF OBJECT_ID(N'dbo.Proc_LeadFeeMaster_GetRequest',N'P') IS NOT NULL DROP PROCEDURE dbo.Proc_LeadFeeMaster_GetRequest;
GO
CREATE PROCEDURE dbo.Proc_LeadFeeMaster_GetRequest @RequestId BIGINT
AS
BEGIN
    SET NOCOUNT ON;
    SELECT RequestId,MasterType,Operation,MasterKey,TargetSRNO,OldProductType,OldProductSubType,
        OldResidencyType,OldStaff,OldValues,NewValues,StatusCode,MakerLoginId,MakerRemarks,
        SubmittedOn,CheckerLoginId,CheckerRemarks,CheckedOn,AttachmentName,AttachmentType,AttachmentData,
        CASE MasterType WHEN 'P' THEN N'Promotion Setup'
            WHEN 'V' THEN N'Promotion Conditions' ELSE N'Arrangement Fee Master' END AS MasterName
    FROM dbo.Lead_Fee_Master_Request WHERE RequestId=@RequestId;
END;
GO

IF OBJECT_ID(N'dbo.Proc_LeadPromotionCondition_GetRules',N'P') IS NOT NULL
    DROP PROCEDURE dbo.Proc_LeadPromotionCondition_GetRules;
GO
CREATE PROCEDURE dbo.Proc_LeadPromotionCondition_GetRules
AS
BEGIN
    SET NOCOUNT ON;
    SELECT R.RuleId,R.RuleName,R.ErrorMessage,R.IsEnabled,
        (SELECT COUNT(*) FROM dbo.Lead_Promotion_Validation_Condition C
         WHERE C.RuleId=R.RuleId) AS ConditionCount,
        (SELECT COUNT(*) FROM dbo.Lead_Promotion_Validation_Allowed A
         WHERE A.RuleId=R.RuleId) AS AllowedPromotionCount
    FROM dbo.Lead_Promotion_Validation_Rule R
    ORDER BY R.RuleName,R.RuleId;
END;
GO

IF OBJECT_ID(N'dbo.Proc_LeadPromotionCondition_GetConditions',N'P') IS NOT NULL
    DROP PROCEDURE dbo.Proc_LeadPromotionCondition_GetConditions;
GO
CREATE PROCEDURE dbo.Proc_LeadPromotionCondition_GetConditions @RuleId INT
AS
BEGIN
    SET NOCOUNT ON;
    SELECT ConditionId,RuleId,ConditionGroup,ConditionSequence,SourceSchema,SourceTable,
        LeadKeyColumn,SourceField,ExpectedValue
    FROM dbo.Lead_Promotion_Validation_Condition
    WHERE RuleId=@RuleId
    ORDER BY ConditionGroup,ConditionSequence,ConditionId;
END;
GO

IF OBJECT_ID(N'dbo.Proc_LeadPromotionCondition_GetAllowed',N'P') IS NOT NULL
    DROP PROCEDURE dbo.Proc_LeadPromotionCondition_GetAllowed;
GO
CREATE PROCEDURE dbo.Proc_LeadPromotionCondition_GetAllowed @RuleId INT
AS
BEGIN
    SET NOCOUNT ON;
    SELECT RuleId,PromotionName
    FROM dbo.Lead_Promotion_Validation_Allowed
    WHERE RuleId=@RuleId
    ORDER BY PromotionName;
END;
GO

IF OBJECT_ID(N'dbo.Proc_LeadFeeMaster_GetAudit',N'P') IS NOT NULL DROP PROCEDURE dbo.Proc_LeadFeeMaster_GetAudit;
GO
CREATE PROCEDURE dbo.Proc_LeadFeeMaster_GetAudit @RequestId BIGINT
AS
BEGIN
    SET NOCOUNT ON;
    SELECT AuditId,ActionName,ActionBy,ActionOn,Remarks,OldValues,NewValues
    FROM dbo.Lead_Fee_Master_Audit WHERE RequestId=@RequestId ORDER BY AuditId DESC;
END;
GO

IF OBJECT_ID(N'dbo.Proc_LeadFeePromotion_Submit',N'P') IS NOT NULL DROP PROCEDURE dbo.Proc_LeadFeePromotion_Submit;
GO
CREATE PROCEDURE dbo.Proc_LeadFeePromotion_Submit
    @MasterType CHAR(1),@TargetSRNO INT=NULL,
    @OldProductType NVARCHAR(300)=NULL,@OldProductSubType NVARCHAR(300)=NULL,
    @OldResidencyType NVARCHAR(200)=NULL,@OldStaff NVARCHAR(200)=NULL,
    @NewValues XML,@MakerLoginId NVARCHAR(100),@MakerRemarks NVARCHAR(1000),
    @AttachmentName NVARCHAR(260)=NULL,@AttachmentType NVARCHAR(150)=NULL,
    @AttachmentData VARBINARY(MAX)=NULL,@RequestId BIGINT OUTPUT
AS
BEGIN
    SET NOCOUNT ON;
    SET XACT_ABORT ON;
    IF @MasterType<>'P' OR @NewValues IS NULL OR @NewValues.exist('/Record[1]')<>1
    BEGIN
        RAISERROR('The promotion data is invalid.',16,1);
        RETURN;
    END;
    IF NULLIF(LTRIM(RTRIM(@MakerLoginId)),N'') IS NULL
    BEGIN
        RAISERROR('Maker ID is required.',16,1);
        RETURN;
    END;
    IF DATALENGTH(@MakerLoginId)>200 OR DATALENGTH(ISNULL(@MakerRemarks,N''))>2000
    BEGIN
        RAISERROR('Maker ID or remarks exceed the supported length.',16,1);
        RETURN;
    END;
    IF DATALENGTH(@AttachmentData)>5242880
    BEGIN
        RAISERROR('Attachment must not exceed 5 MB.',16,1);
        RETURN;
    END;
    IF @AttachmentData IS NOT NULL AND (NULLIF(@AttachmentName,N'') IS NULL OR NULLIF(@AttachmentType,N'') IS NULL)
    BEGIN
        RAISERROR('Attachment name and type are required.',16,1);
        RETURN;
    END;

    DECLARE @PromotionKey NVARCHAR(200)=LTRIM(RTRIM(@NewValues.value('string((/Record/PromotionKey)[1])','NVARCHAR(200)'))),
        @PromotionName NVARCHAR(200)=LTRIM(RTRIM(@NewValues.value('string((/Record/PromotionName)[1])','NVARCHAR(200)'))),
        @CreatePromotion BIT=CONVERT(BIT,ISNULL(NULLIF(@NewValues.value('string((/Record/CreatePromotion)[1])','NVARCHAR(10)'),N''),N'0')),
        @RenameFromKey NVARCHAR(200)=NULLIF(LTRIM(RTRIM(@NewValues.value('string((/Record/RenameFromKey)[1])','NVARCHAR(200)'))),N''),
        @Status NCHAR(1)=COALESCE(NULLIF(@NewValues.value('string((/Record/PromotionStatus)[1])','NCHAR(1)'),N''),
            NULLIF(@NewValues.value('string((/Record/MasterStatus)[1])','NCHAR(1)'),N'')),
        @DiscountText NVARCHAR(100)=NULLIF(LTRIM(RTRIM(@NewValues.value('string((/Record/DiscountPerc)[1])','NVARCHAR(100)'))),N''),
        @StartText NVARCHAR(30)=NULLIF(LTRIM(RTRIM(@NewValues.value('string((/Record/StartDate)[1])','NVARCHAR(30)'))),N''),
        @EndText NVARCHAR(30)=NULLIF(LTRIM(RTRIM(@NewValues.value('string((/Record/EndDate)[1])','NVARCHAR(30)'))),N''),
        @Discount DECIMAL(20,4),@StartDate DATE,@EndDate DATE,@Operation CHAR(1),@OldValues XML=NULL;

    IF NULLIF(@PromotionKey,N'') IS NULL OR NULLIF(@PromotionName,N'') IS NULL
    BEGIN
        RAISERROR('Promotion key and display name are required.',16,1);
        RETURN;
    END;
    IF @Status NOT IN (N'A',N'I',N'D')
    BEGIN
        RAISERROR('Promotion status must be Active or Inactive.',16,1);
        RETURN;
    END;
    SET @Status=CASE WHEN @Status=N'A' THEN N'A' ELSE N'I' END;
    IF @DiscountText IS NOT NULL AND
       (CONVERT(DECIMAL(20,4),@DiscountText) IS NULL OR CONVERT(DECIMAL(20,4),@DiscountText) NOT BETWEEN 0 AND 100)
    BEGIN
        RAISERROR('Master discount must be between 0 and 100.',16,1);
        RETURN;
    END;
    SET @Discount=COALESCE(CONVERT(DECIMAL(20,4),@DiscountText),0);
    IF @StartText IS NOT NULL AND ISDATE(@StartText)=0
    BEGIN
        RAISERROR('Promotion start date is invalid.',16,1);
        RETURN;
    END;
    IF @EndText IS NOT NULL AND ISDATE(@EndText)=0
    BEGIN
        RAISERROR('Promotion end date is invalid.',16,1);
        RETURN;
    END;
    SET @StartDate=CONVERT(DATE,@StartText,23);
    SET @EndDate=CONVERT(DATE,@EndText,23);
    IF @StartDate IS NOT NULL AND @EndDate IS NOT NULL AND @StartDate>@EndDate
    BEGIN
        RAISERROR('Promotion end date must be on or after start date.',16,1);
        RETURN;
    END;
    IF ISNULL(@NewValues.value('string((/Record/UsePromotionFeeRates)[1])','NVARCHAR(10)'),N'') NOT IN ('0','1')
       OR ISNULL(@NewValues.value('string((/Record/UsePromotionMasterFeeLimits)[1])','NVARCHAR(10)'),N'') NOT IN ('0','1')
       OR ISNULL(@NewValues.value('string((/Record/SkipMasterDiscount)[1])','NVARCHAR(10)'),N'') NOT IN ('0','1')
    BEGIN
        RAISERROR('Promotion fee selection flags are invalid.',16,1);
        RETURN;
    END;
    IF EXISTS
    (
        SELECT 1 FROM (VALUES
            (CONVERT(DECIMAL(20,4),NULLIF(@NewValues.value('string((/Record/FEE_APV)[1])','NVARCHAR(100)'),N'')),
             NULLIF(@NewValues.value('string((/Record/FEE_APV)[1])','NVARCHAR(100)'),N'')),
            (CONVERT(DECIMAL(20,4),NULLIF(@NewValues.value('string((/Record/FEE_Buyout)[1])','NVARCHAR(100)'),N'')),
             NULLIF(@NewValues.value('string((/Record/FEE_Buyout)[1])','NVARCHAR(100)'),N'')),
            (CONVERT(DECIMAL(20,4),NULLIF(@NewValues.value('string((/Record/FEE_Cashout)[1])','NVARCHAR(100)'),N'')),
             NULLIF(@NewValues.value('string((/Record/FEE_Cashout)[1])','NVARCHAR(100)'),N'')),
            (CONVERT(DECIMAL(20,4),NULLIF(@NewValues.value('string((/Record/FEE_Equity)[1])','NVARCHAR(100)'),N'')),
             NULLIF(@NewValues.value('string((/Record/FEE_Equity)[1])','NVARCHAR(100)'),N'')),
            (CONVERT(DECIMAL(20,4),NULLIF(@NewValues.value('string((/Record/FEE_FV)[1])','NVARCHAR(100)'),N'')),
             NULLIF(@NewValues.value('string((/Record/FEE_FV)[1])','NVARCHAR(100)'),N'')),
            (CONVERT(DECIMAL(20,4),NULLIF(@NewValues.value('string((/Record/FEE_MBRE)[1])','NVARCHAR(100)'),N'')),
             NULLIF(@NewValues.value('string((/Record/FEE_MBRE)[1])','NVARCHAR(100)'),N'')),
            (CONVERT(DECIMAL(20,4),NULLIF(@NewValues.value('string((/Record/FEE_OPV)[1])','NVARCHAR(100)'),N'')),
             NULLIF(@NewValues.value('string((/Record/FEE_OPV)[1])','NVARCHAR(100)'),N'')),
            (CONVERT(DECIMAL(20,4),NULLIF(@NewValues.value('string((/Record/FEE_Topup)[1])','NVARCHAR(100)'),N'')),
             NULLIF(@NewValues.value('string((/Record/FEE_Topup)[1])','NVARCHAR(100)'),N''))
        ) Rates(RateValue,RateText)
        WHERE RateText IS NOT NULL AND (RateValue IS NULL OR RateValue NOT BETWEEN 0 AND 100)
    )
    BEGIN
        RAISERROR('Promotion fee rates must be between 0 and 100.',16,1);
        RETURN;
    END;
    DECLARE @MinFee DECIMAL(20,2),@MaxFee DECIMAL(20,2),
        @MinFeeResident DECIMAL(20,2),@MinFeeNonResident DECIMAL(20,2),
        @MaxFeeResident DECIMAL(20,2),@MaxFeeNonResident DECIMAL(20,2);
    SET @MinFee=CONVERT(DECIMAL(20,2),NULLIF(@NewValues.value('string((/Record/MIN_FEE)[1])','NVARCHAR(100)'),N''));
    SET @MaxFee=CONVERT(DECIMAL(20,2),NULLIF(@NewValues.value('string((/Record/MAX_FEE)[1])','NVARCHAR(100)'),N''));
    SET @MinFeeResident=CONVERT(DECIMAL(20,2),NULLIF(@NewValues.value('string((/Record/MIN_FEE_RESIDENT)[1])','NVARCHAR(100)'),N''));
    SET @MinFeeNonResident=CONVERT(DECIMAL(20,2),NULLIF(@NewValues.value('string((/Record/MIN_FEE_NON_RESIDENT)[1])','NVARCHAR(100)'),N''));
    SET @MaxFeeResident=CONVERT(DECIMAL(20,2),NULLIF(@NewValues.value('string((/Record/MAX_FEE_RESIDENT)[1])','NVARCHAR(100)'),N''));
    SET @MaxFeeNonResident=CONVERT(DECIMAL(20,2),NULLIF(@NewValues.value('string((/Record/MAX_FEE_NON_RESIDENT)[1])','NVARCHAR(100)'),N''));
    IF (@NewValues.value('string((/Record/MIN_FEE)[1])','NVARCHAR(100)')<>N'' AND @MinFee IS NULL)
       OR (@NewValues.value('string((/Record/MAX_FEE)[1])','NVARCHAR(100)')<>N'' AND @MaxFee IS NULL)
       OR (@NewValues.value('string((/Record/MIN_FEE_RESIDENT)[1])','NVARCHAR(100)')<>N'' AND @MinFeeResident IS NULL)
       OR (@NewValues.value('string((/Record/MIN_FEE_NON_RESIDENT)[1])','NVARCHAR(100)')<>N'' AND @MinFeeNonResident IS NULL)
       OR (@NewValues.value('string((/Record/MAX_FEE_RESIDENT)[1])','NVARCHAR(100)')<>N'' AND @MaxFeeResident IS NULL)
       OR (@NewValues.value('string((/Record/MAX_FEE_NON_RESIDENT)[1])','NVARCHAR(100)')<>N'' AND @MaxFeeNonResident IS NULL)
       OR @MinFee<0 OR @MaxFee<0 OR @MinFeeResident<0 OR @MinFeeNonResident<0
       OR @MaxFeeResident<0 OR @MaxFeeNonResident<0
       OR (@MinFee IS NOT NULL AND @MaxFee IS NOT NULL AND @MinFee>@MaxFee)
       OR (@MinFeeResident IS NOT NULL AND @MaxFeeResident IS NOT NULL AND @MinFeeResident>@MaxFeeResident)
       OR (@MinFeeNonResident IS NOT NULL AND @MaxFeeNonResident IS NOT NULL AND @MinFeeNonResident>@MaxFeeNonResident)
       OR (@MinFee IS NOT NULL AND @MaxFeeResident IS NOT NULL AND @MinFee>@MaxFeeResident)
       OR (@MinFee IS NOT NULL AND @MaxFeeNonResident IS NOT NULL AND @MinFee>@MaxFeeNonResident)
    BEGIN
        RAISERROR('Promotion minimum and maximum fees are invalid.',16,1);
        RETURN;
    END;
    IF (@MinFeeResident IS NOT NULL OR @MinFeeNonResident IS NOT NULL
        OR @MaxFeeResident IS NOT NULL OR @MaxFeeNonResident IS NOT NULL)
       AND @NewValues.value('string((/Record/UsePromotionMasterFeeLimits)[1])','NVARCHAR(10)')<>'1'
    BEGIN
        RAISERROR('Enable promotion Min/Max fees when configuring residency-specific minimum or maximum fees.',16,1);
        RETURN;
    END;

    SET @Operation=CASE WHEN @CreatePromotion=1 THEN 'I' ELSE 'U' END;
    IF @Operation='I'
    BEGIN
        IF ISNULL(@TargetSRNO,0)<>0 OR EXISTS(SELECT 1 FROM dbo.Lead_Promotion_master WHERE PromotionName=@PromotionKey)
        BEGIN
            RAISERROR('A promotion with this key already exists.',16,1);
            RETURN;
        END;
        IF @RenameFromKey IS NOT NULL AND @RenameFromKey=@PromotionKey
        BEGIN
            RAISERROR('Rename must use a new promotion key.',16,1);
            RETURN;
        END;
        IF @RenameFromKey IS NOT NULL AND NOT EXISTS
            (SELECT 1 FROM dbo.Lead_Promotion_master WHERE PromotionName=@RenameFromKey)
        BEGIN
            RAISERROR('The promotion selected for rename no longer exists.',16,1);
            RETURN;
        END;
    END
    ELSE
    BEGIN
        IF @RenameFromKey IS NOT NULL OR ISNULL(@TargetSRNO,0)<=0
        BEGIN
            RAISERROR('Only a new promotion can use the rename operation.',16,1);
            RETURN;
        END;
        IF NOT EXISTS(SELECT 1 FROM dbo.Lead_Promotion_master
            WHERE SRNO=@TargetSRNO AND PromotionName=@PromotionKey)
        BEGIN
            RAISERROR('The promotion changed or no longer exists.',16,1);
            RETURN;
        END;
        SELECT @OldValues=(SELECT SRNO,PromotionName,PromotionDisplayName,DiscountPerc,StartDate,EndDate,Status,
            FEE_APV,FEE_Buyout,FEE_Cashout,FEE_Equity,FEE_FV,FEE_MBRE,FEE_OPV,FEE_Topup,
            UsePromotionFeeRates,MIN_FEE,MAX_FEE,MIN_FEE_RESIDENT,MIN_FEE_NON_RESIDENT,
            MAX_FEE_RESIDENT,MAX_FEE_NON_RESIDENT,
            UsePromotionFeeLimits,SKIP_MASTER_DISCOUNT
            FROM dbo.Lead_Promotion_master WHERE SRNO=@TargetSRNO
            FOR XML PATH('Record'),ELEMENTS XSINIL,TYPE);
    END;

    BEGIN TRANSACTION;
    IF EXISTS(SELECT 1 FROM dbo.Lead_Fee_Master_Request WITH(UPDLOCK,HOLDLOCK)
        WHERE MasterType='P' AND MasterKey=N'P|'+@PromotionKey AND StatusCode='P')
    BEGIN
        ROLLBACK TRANSACTION;
        RAISERROR('A pending request already exists for this promotion.',16,1);
        RETURN;
    END;
    INSERT dbo.Lead_Fee_Master_Request
        (MasterType,Operation,MasterKey,TargetSRNO,OldValues,NewValues,MakerLoginId,MakerRemarks,
         AttachmentName,AttachmentType,AttachmentData)
    VALUES('P',@Operation,N'P|'+@PromotionKey,NULLIF(@TargetSRNO,0),@OldValues,@NewValues,
        @MakerLoginId,ISNULL(@MakerRemarks,N''),@AttachmentName,@AttachmentType,@AttachmentData);
    SET @RequestId=SCOPE_IDENTITY();
    INSERT dbo.Lead_Fee_Master_Audit(RequestId,ActionName,ActionBy,OldValues,NewValues,Remarks)
    VALUES(@RequestId,'SUBMITTED',@MakerLoginId,@OldValues,@NewValues,@MakerRemarks);
    COMMIT TRANSACTION;
END;
GO

IF OBJECT_ID(N'dbo.Proc_LeadFeeMaster_Submit',N'P') IS NOT NULL DROP PROCEDURE dbo.Proc_LeadFeeMaster_Submit;
GO
CREATE PROCEDURE dbo.Proc_LeadFeeMaster_Submit
    @MasterType CHAR(1),@TargetSRNO INT=NULL,
    @OldProductType NVARCHAR(300)=NULL,@OldProductSubType NVARCHAR(300)=NULL,
    @OldResidencyType NVARCHAR(200)=NULL,@OldStaff NVARCHAR(200)=NULL,
    @NewValues XML,@MakerLoginId NVARCHAR(100),@MakerRemarks NVARCHAR(1000),
    @AttachmentName NVARCHAR(260)=NULL,@AttachmentType NVARCHAR(150)=NULL,
    @AttachmentData VARBINARY(MAX)=NULL,@RequestId BIGINT OUTPUT
AS
BEGIN
    SET NOCOUNT ON;
    SET XACT_ABORT ON;
    IF @MasterType<>'F' OR @NewValues IS NULL OR @NewValues.exist('/Record[1]')<>1
    BEGIN
        RAISERROR('Only Arrangement Fee Master rows can be submitted through this procedure.',16,1);
        RETURN;
    END;
    IF NULLIF(LTRIM(RTRIM(@MakerLoginId)),N'') IS NULL
    BEGIN
        RAISERROR('Maker ID is required.',16,1);
        RETURN;
    END;
    IF DATALENGTH(@MakerLoginId)>200 OR DATALENGTH(ISNULL(@MakerRemarks,N''))>2000
    BEGIN
        RAISERROR('Maker ID or remarks exceed the supported length.',16,1);
        RETURN;
    END;
    IF DATALENGTH(@AttachmentData)>5242880
    BEGIN
        RAISERROR('Attachment must not exceed 5 MB.',16,1);
        RETURN;
    END;
    IF @AttachmentData IS NOT NULL AND (NULLIF(@AttachmentName,N'') IS NULL OR NULLIF(@AttachmentType,N'') IS NULL)
    BEGIN
        RAISERROR('Attachment name and type are required.',16,1);
        RETURN;
    END;

    DECLARE @ProductType NVARCHAR(300)=NULLIF(LTRIM(RTRIM(@NewValues.value('string((/Record/PRODUCT_TYPE)[1])','NVARCHAR(300)'))),N''),
        @ProductSubType NVARCHAR(300)=NULLIF(LTRIM(RTRIM(@NewValues.value('string((/Record/Product_SubTYPE)[1])','NVARCHAR(300)'))),N''),
        @ResidencyType NVARCHAR(200)=NULLIF(LTRIM(RTRIM(@NewValues.value('string((/Record/Residency_Type)[1])','NVARCHAR(200)'))),N''),
        @Staff NVARCHAR(20)=@NewValues.value('string((/Record/Staff)[1])','NVARCHAR(20)'),
        @Operation CHAR(1),@MasterKey NVARCHAR(1100),@OldValues XML=NULL;
    IF @ProductType IS NULL OR @ProductSubType IS NULL OR @ResidencyType IS NULL
       OR @Staff NOT IN ('Yes','No') OR @NewValues.value('string((/Record/Status)[1])','NCHAR(1)') NOT IN ('A','I')
       OR @NewValues.value('string((/Record/Is_VAT_Applicable)[1])','NVARCHAR(10)') NOT IN ('0','1')
    BEGIN
        RAISERROR('Arrangement fee key fields, status, or VAT flag are invalid.',16,1);
        RETURN;
    END;

    IF EXISTS
    (
        SELECT 1
        FROM (VALUES
            (CONVERT(DECIMAL(20,4),@NewValues.value('string((/Record/FEE_FV)[1])','NVARCHAR(100)'))),
            (CONVERT(DECIMAL(20,4),@NewValues.value('string((/Record/FEE_OPV)[1])','NVARCHAR(100)'))),
            (CONVERT(DECIMAL(20,4),@NewValues.value('string((/Record/FEE_APV)[1])','NVARCHAR(100)'))),
            (CONVERT(DECIMAL(20,4),@NewValues.value('string((/Record/FEE_Buyout)[1])','NVARCHAR(100)'))),
            (CONVERT(DECIMAL(20,4),@NewValues.value('string((/Record/FEE_Topup)[1])','NVARCHAR(100)'))),
            (CONVERT(DECIMAL(20,4),@NewValues.value('string((/Record/FEE_Equity)[1])','NVARCHAR(100)'))),
            (CONVERT(DECIMAL(20,4),@NewValues.value('string((/Record/FEE_Cashout)[1])','NVARCHAR(100)'))),
            (CONVERT(DECIMAL(20,4),@NewValues.value('string((/Record/FEE_MBRE)[1])','NVARCHAR(100)'))),
            (CONVERT(DECIMAL(20,4),@NewValues.value('string((/Record/FEE_APP)[1])','NVARCHAR(100)'))),
            (CONVERT(DECIMAL(20,4),@NewValues.value('string((/Record/FEE_ACC)[1])','NVARCHAR(100)'))),
            (CONVERT(DECIMAL(20,2),@NewValues.value('string((/Record/MIN_FEE)[1])','NVARCHAR(100)'))),
            (CONVERT(DECIMAL(20,2),@NewValues.value('string((/Record/MAX_FEE)[1])','NVARCHAR(100)')))
        ) ValuesToCheck(Value)
        WHERE Value IS NULL OR Value<0
    )
    BEGIN
        RAISERROR('Arrangement fee values must be valid non-negative numbers.',16,1);
        RETURN;
    END;
    IF CONVERT(DECIMAL(20,2),@NewValues.value('string((/Record/MAX_FEE)[1])','NVARCHAR(100)'))
       < CONVERT(DECIMAL(20,2),@NewValues.value('string((/Record/MIN_FEE)[1])','NVARCHAR(100)'))
    BEGIN
        RAISERROR('MAX_FEE must be greater than or equal to MIN_FEE.',16,1);
        RETURN;
    END;

    SET @Operation=CASE WHEN @TargetSRNO IS NULL OR @TargetSRNO=0 THEN 'I' ELSE 'U' END;
    SET @MasterKey=N'F|'+@ProductType+N'|'+@ProductSubType+N'|'+@ResidencyType+N'|'+@Staff;
    IF @Operation='U'
    BEGIN
        SELECT @OldValues=(SELECT PRODUCT_TYPE,Product_SubTYPE,Residency_Type,Staff,FEE_FV,FEE_OPV,FEE_APV,
            FEE_Buyout,FEE_Topup,FEE_Equity,FEE_Cashout,FEE_MBRE,FEE_APP,FEE_ACC,MIN_FEE,MAX_FEE,
            Status,CreatedBy_User,Createdon_Date,Updatedby_User,Updatedon_Date,Is_VAT_Applicable
            FROM dbo.LEAD_ARR_FEE_MASTER
            WHERE PRODUCT_TYPE=@OldProductType AND Product_SubTYPE=@OldProductSubType
              AND Residency_Type=@OldResidencyType AND Staff=@OldStaff
            FOR XML PATH('Record'),ELEMENTS XSINIL,TYPE);
        IF @OldValues IS NULL
        BEGIN
            RAISERROR('The arrangement fee row no longer exists.',16,1);
            RETURN;
        END;
    END
    ELSE IF EXISTS(SELECT 1 FROM dbo.LEAD_ARR_FEE_MASTER WHERE PRODUCT_TYPE=@ProductType
        AND Product_SubTYPE=@ProductSubType AND Residency_Type=@ResidencyType AND Staff=@Staff)
    BEGIN
        RAISERROR('An arrangement fee row with these key fields already exists.',16,1);
        RETURN;
    END;

    BEGIN TRANSACTION;
    IF EXISTS(SELECT 1 FROM dbo.Lead_Fee_Master_Request WITH(UPDLOCK,HOLDLOCK)
        WHERE MasterType='F' AND MasterKey=@MasterKey AND StatusCode='P')
    BEGIN
        ROLLBACK TRANSACTION;
        RAISERROR('A pending request already exists for this arrangement fee row.',16,1);
        RETURN;
    END;
    INSERT dbo.Lead_Fee_Master_Request
        (MasterType,Operation,MasterKey,TargetSRNO,OldProductType,OldProductSubType,
         OldResidencyType,OldStaff,OldValues,NewValues,MakerLoginId,MakerRemarks,
         AttachmentName,AttachmentType,AttachmentData)
    VALUES('F',@Operation,@MasterKey,NULLIF(@TargetSRNO,0),@OldProductType,@OldProductSubType,
        @OldResidencyType,@OldStaff,@OldValues,@NewValues,@MakerLoginId,@MakerRemarks,
        @AttachmentName,@AttachmentType,@AttachmentData);
    SET @RequestId=SCOPE_IDENTITY();
    INSERT dbo.Lead_Fee_Master_Audit(RequestId,ActionName,ActionBy,OldValues,NewValues,Remarks)
    VALUES(@RequestId,'SUBMITTED',@MakerLoginId,@OldValues,@NewValues,@MakerRemarks);
    COMMIT TRANSACTION;
END;
GO

IF OBJECT_ID(N'dbo.Proc_LeadPromotionCondition_Submit',N'P') IS NOT NULL
    DROP PROCEDURE dbo.Proc_LeadPromotionCondition_Submit;
GO
CREATE PROCEDURE dbo.Proc_LeadPromotionCondition_Submit
    @Operation CHAR(1),@NewValues XML,@MakerLoginId NVARCHAR(100),
    @MakerRemarks NVARCHAR(1000),@RequestId BIGINT OUTPUT
WITH EXECUTE AS OWNER
AS
BEGIN
    SET NOCOUNT ON;
    SET XACT_ABORT ON;
    SET @RequestId=NULL;
    IF @Operation IS NULL OR @Operation NOT IN('I','U','C','D')
       OR @NewValues IS NULL OR @NewValues.exist('/Record[1]')<>1
    BEGIN
        RAISERROR('A valid promotion-condition operation and record are required.',16,1);
        RETURN;
    END;
    IF NULLIF(LTRIM(RTRIM(@MakerLoginId)),N'') IS NULL OR DATALENGTH(@MakerLoginId)>200
       OR DATALENGTH(ISNULL(@MakerRemarks,N''))>2000
    BEGIN
        RAISERROR('Maker ID and remarks are required and must be within their supported lengths.',16,1);
        RETURN;
    END;

    DECLARE @Entity NVARCHAR(20)=@NewValues.value('string((/Record/Entity)[1])','NVARCHAR(20)'),
        @RuleId INT=CONVERT(INT,NULLIF(@NewValues.value('string((/Record/RuleId)[1])','NVARCHAR(20)'),N'')),
        @ConditionId INT=CONVERT(INT,NULLIF(@NewValues.value('string((/Record/ConditionId)[1])','NVARCHAR(20)'),N'')),
        @RuleName NVARCHAR(200)=LTRIM(RTRIM(@NewValues.value('string((/Record/RuleName)[1])','NVARCHAR(200)'))),
        @PromotionName NVARCHAR(200)=LTRIM(RTRIM(@NewValues.value('string((/Record/PromotionName)[1])','NVARCHAR(200)'))),
        @ConditionGroup INT=CONVERT(INT,NULLIF(@NewValues.value('string((/Record/ConditionGroup)[1])','NVARCHAR(20)'),N'')),
        @ConditionSequence INT=CONVERT(INT,NULLIF(@NewValues.value('string((/Record/ConditionSequence)[1])','NVARCHAR(20)'),N'')),
        @SourceSchema SYSNAME=@NewValues.value('string((/Record/SourceSchema)[1])','NVARCHAR(128)'),
        @SourceTable SYSNAME=@NewValues.value('string((/Record/SourceTable)[1])','NVARCHAR(128)'),
        @LeadKeyColumn SYSNAME=@NewValues.value('string((/Record/LeadKeyColumn)[1])','NVARCHAR(128)'),
        @SourceField SYSNAME=@NewValues.value('string((/Record/SourceField)[1])','NVARCHAR(128)'),
        @ExpectedValue NVARCHAR(4000)=@NewValues.value('string((/Record/ExpectedValue)[1])','NVARCHAR(4000)'),
        @RuleErrorMessage NVARCHAR(1000)=@NewValues.value('string((/Record/ErrorMessage)[1])','NVARCHAR(1000)'),
        @IsEnabled BIT=CONVERT(BIT,NULLIF(@NewValues.value('string((/Record/IsEnabled)[1])','NVARCHAR(10)'),N'')),
        @MasterKey NVARCHAR(1100),@OldValues XML=NULL,@SourceConditionId INT;

    IF @Entity=N'Rule'
    BEGIN
        DECLARE @RuleConditions TABLE
        (
            RowNumber INT IDENTITY(1,1) NOT NULL,
            ConditionGroup INT NULL,ConditionSequence INT NULL,SourceSchema SYSNAME NULL,
            SourceTable SYSNAME NULL,LeadKeyColumn SYSNAME NULL,SourceField SYSNAME NULL,
            ExpectedValue NVARCHAR(4000) NULL
        );
        DECLARE @RuleAllowed TABLE(RowNumber INT IDENTITY(1,1) NOT NULL,PromotionName NVARCHAR(200) NULL);
        INSERT @RuleConditions
            (ConditionGroup,ConditionSequence,SourceSchema,SourceTable,LeadKeyColumn,SourceField,ExpectedValue)
        SELECT
            NULLIF(C.value('(ConditionGroup/text())[1]','NVARCHAR(20)'),N''),
            NULLIF(C.value('(ConditionSequence/text())[1]','NVARCHAR(20)'),N''),
            NULLIF(C.value('(SourceSchema/text())[1]','NVARCHAR(128)'),N''),
            NULLIF(C.value('(SourceTable/text())[1]','NVARCHAR(128)'),N''),
            NULLIF(C.value('(LeadKeyColumn/text())[1]','NVARCHAR(128)'),N''),
            NULLIF(C.value('(SourceField/text())[1]','NVARCHAR(128)'),N''),
            NULLIF(LTRIM(RTRIM(C.value('(ExpectedValue/text())[1]','NVARCHAR(4000)'))),N'')
        FROM @NewValues.nodes('/Record/Conditions/Condition') AS X(C);
        INSERT @RuleAllowed(PromotionName)
        SELECT NULLIF(LTRIM(RTRIM(P.value('(PromotionName/text())[1]','NVARCHAR(200)'))),N'')
        FROM @NewValues.nodes('/Record/AllowedPromotions/Promotion') AS X(P);

        IF @Operation NOT IN('I','U') OR NULLIF(@RuleName,N'') IS NULL
           OR NULLIF(LTRIM(RTRIM(@RuleErrorMessage)),N'') IS NULL OR @IsEnabled IS NULL
           OR (@Operation='I' AND @RuleId IS NOT NULL)
           OR (@Operation='U' AND (@RuleId IS NULL OR NOT EXISTS
                (SELECT 1 FROM dbo.Lead_Promotion_Validation_Rule WHERE RuleId=@RuleId)))
           OR EXISTS(SELECT 1 FROM dbo.Lead_Promotion_Validation_Rule
                WHERE RuleName=@RuleName AND (@RuleId IS NULL OR RuleId<>@RuleId))
        BEGIN
            RAISERROR('The validation rule is invalid, missing, or its name already exists.',16,1);
            RETURN;
        END;
        IF @IsEnabled=1 AND (NOT EXISTS(SELECT 1 FROM @RuleConditions)
            OR NOT EXISTS(SELECT 1 FROM @RuleAllowed))
        BEGIN
            RAISERROR('An enabled validation rule requires at least one condition and one allowed promotion.',16,1);
            RETURN;
        END;
        IF EXISTS
        (
            SELECT 1 FROM @RuleConditions C
            WHERE C.ConditionGroup IS NULL OR C.ConditionGroup<1
               OR C.ConditionSequence IS NULL OR C.ConditionSequence<1
               OR C.SourceSchema IS NULL OR C.SourceTable IS NULL
               OR C.LeadKeyColumn IS NULL OR C.SourceField IS NULL
               OR C.ExpectedValue IS NULL
               OR NOT EXISTS
               (
                   SELECT 1
                   FROM sys.tables T
                   INNER JOIN sys.schemas S ON S.schema_id=T.schema_id
                   WHERE S.name=C.SourceSchema AND T.name=C.SourceTable
                     AND EXISTS(SELECT 1 FROM sys.columns KC WHERE KC.object_id=T.object_id AND KC.name=C.LeadKeyColumn)
                     AND EXISTS(SELECT 1 FROM sys.columns FC WHERE FC.object_id=T.object_id AND FC.name=C.SourceField)
               )
        )
        BEGIN
            RAISERROR('Every rule condition must reference a valid table, lead key, field, group, sequence, and expected value.',16,1);
            RETURN;
        END;
        IF EXISTS
        (
            SELECT 1 FROM @RuleConditions A
            INNER JOIN @RuleConditions B ON B.RowNumber>A.RowNumber
                AND B.ConditionGroup=A.ConditionGroup
                AND B.ConditionSequence=A.ConditionSequence
                AND (B.SourceSchema<>A.SourceSchema OR B.SourceTable<>A.SourceTable
                    OR B.LeadKeyColumn<>A.LeadKeyColumn OR B.SourceField<>A.SourceField)
        )
        BEGIN
            RAISERROR('Conditions with the same group and sequence must use the same source field.',16,1);
            RETURN;
        END;
        IF EXISTS
        (
            SELECT 1 FROM @RuleAllowed A
            WHERE A.PromotionName IS NULL
               OR NOT EXISTS(SELECT 1 FROM dbo.Lead_Promotion_master P WHERE P.PromotionName=A.PromotionName)
        ) OR EXISTS
        (
            SELECT 1 FROM @RuleAllowed A
            INNER JOIN @RuleAllowed B ON B.RowNumber>A.RowNumber AND B.PromotionName=A.PromotionName
        )
        BEGIN
            RAISERROR('Allowed promotions must be unique canonical promotion keys.',16,1);
            RETURN;
        END;

        IF @Operation='U'
        BEGIN
            SELECT @OldValues=
            (
                SELECT R.RuleId,R.RuleName,R.ErrorMessage,R.IsEnabled,
                    (SELECT C.ConditionGroup,C.ConditionSequence,C.SourceSchema,C.SourceTable,
                        C.LeadKeyColumn,C.SourceField,C.ExpectedValue
                     FROM dbo.Lead_Promotion_Validation_Condition C
                     WHERE C.RuleId=R.RuleId
                     ORDER BY C.ConditionGroup,C.ConditionSequence
                     FOR XML PATH('Condition'),ROOT('Conditions'),TYPE),
                    (SELECT A.PromotionName
                     FROM dbo.Lead_Promotion_Validation_Allowed A
                     WHERE A.RuleId=R.RuleId
                     ORDER BY A.PromotionName
                     FOR XML PATH('Promotion'),ROOT('AllowedPromotions'),TYPE)
                FROM dbo.Lead_Promotion_Validation_Rule R
                WHERE R.RuleId=@RuleId
                FOR XML PATH('Record'),TYPE
            );
            IF @OldValues IS NULL
            BEGIN
                RAISERROR('The validation rule changed before this update was submitted.',16,1);
                RETURN;
            END;
        END;
        IF @Operation='I'
            SET @MasterKey=N'V|R|I|'+CONVERT(NVARCHAR(36),NEWID());
        ELSE
            SET @MasterKey=N'V|R|U|'+CONVERT(NVARCHAR(20),@RuleId);
    END
    ELSE IF @Entity=N'Condition'
    BEGIN
        SET @SourceConditionId=CONVERT(INT,NULLIF(@NewValues.value('string((/SourceConditionId)[1])','NVARCHAR(20)'),N''));
        IF @Operation NOT IN('I','C','D') OR @RuleId IS NULL
        BEGIN
            RAISERROR('A valid rule and condition operation are required.',16,1);
            RETURN;
        END;
        IF @Operation='D'
        BEGIN
            IF EXISTS(SELECT 1 FROM dbo.Lead_Promotion_Validation_Rule
                WHERE RuleId=@RuleId AND IsEnabled=1)
               AND (SELECT COUNT(*) FROM dbo.Lead_Promotion_Validation_Condition WHERE RuleId=@RuleId)<=1
            BEGIN
                RAISERROR('The final condition of an enabled rule cannot be deleted. Keep a condition or disable the rule through an approved deployment.',16,1);
                RETURN;
            END;
            SELECT @OldValues=(SELECT ConditionId,RuleId,ConditionGroup,ConditionSequence,
                    SourceSchema,SourceTable,LeadKeyColumn,SourceField,ExpectedValue
                FROM dbo.Lead_Promotion_Validation_Condition
                WHERE ConditionId=@ConditionId AND RuleId=@RuleId
                FOR XML PATH('Record'),ELEMENTS XSINIL,TYPE);
            IF @OldValues IS NULL
            BEGIN
                RAISERROR('The promotion condition no longer exists.',16,1);
                RETURN;
            END;
            SET @MasterKey=N'V|C|D|'+CONVERT(NVARCHAR(20),@RuleId)+N'|'+CONVERT(NVARCHAR(20),@ConditionId);
        END
        ELSE
        BEGIN
            IF NOT EXISTS(SELECT 1 FROM dbo.Lead_Promotion_Validation_Rule WHERE RuleId=@RuleId)
               OR @ConditionGroup IS NULL OR @ConditionGroup<1
               OR @ConditionSequence IS NULL OR @ConditionSequence<1
               OR NULLIF(@SourceSchema,N'') IS NULL OR NULLIF(@SourceTable,N'') IS NULL
               OR NULLIF(@LeadKeyColumn,N'') IS NULL OR NULLIF(@SourceField,N'') IS NULL
               OR @ExpectedValue IS NULL
            BEGIN
                RAISERROR('A condition requires a valid rule, group, sequence, source table, key column, field, and expected value.',16,1);
                RETURN;
            END;
            IF @Operation='C' AND (@SourceConditionId IS NULL OR NOT EXISTS
                (SELECT 1 FROM dbo.Lead_Promotion_Validation_Condition
                 WHERE ConditionId=@SourceConditionId AND RuleId=@RuleId))
            BEGIN
                RAISERROR('The condition selected for cloning no longer exists.',16,1);
                RETURN;
            END;
            IF @Operation='C'
                SELECT @OldValues=(SELECT ConditionId,RuleId,ConditionGroup,ConditionSequence,
                        SourceSchema,SourceTable,LeadKeyColumn,SourceField,ExpectedValue
                    FROM dbo.Lead_Promotion_Validation_Condition
                    WHERE ConditionId=@SourceConditionId AND RuleId=@RuleId
                    FOR XML PATH('Record'),ELEMENTS XSINIL,TYPE);
            IF OBJECT_ID(QUOTENAME(@SourceSchema)+N'.'+QUOTENAME(@SourceTable),N'U') IS NULL
               OR NOT EXISTS
               (
                   SELECT 1 FROM sys.columns ColumnInfo
                   INNER JOIN sys.objects TableInfo ON TableInfo.object_id=ColumnInfo.object_id
                   INNER JOIN sys.schemas SchemaInfo ON SchemaInfo.schema_id=TableInfo.schema_id
                   WHERE SchemaInfo.name=@SourceSchema AND TableInfo.name=@SourceTable
                     AND ColumnInfo.name IN(@LeadKeyColumn,@SourceField)
                   GROUP BY TableInfo.object_id
                   HAVING COUNT(DISTINCT ColumnInfo.name)=CASE WHEN @LeadKeyColumn=@SourceField THEN 1 ELSE 2 END
               )
            BEGIN
                RAISERROR('The condition source table or configured columns do not exist.',16,1);
                RETURN;
            END;
            IF EXISTS
            (
                SELECT 1 FROM dbo.Lead_Promotion_Validation_Condition
                WHERE RuleId=@RuleId AND ConditionGroup=@ConditionGroup
                  AND ConditionSequence=@ConditionSequence
                  AND (SourceSchema<>@SourceSchema OR SourceTable<>@SourceTable
                       OR LeadKeyColumn<>@LeadKeyColumn OR SourceField<>@SourceField)
            )
            BEGIN
                RAISERROR('Conditions with the same group and sequence must use the same source field.',16,1);
                RETURN;
            END;
            SET @MasterKey=N'V|C|'+CASE WHEN @Operation='C' THEN N'C|' ELSE N'I|' END
                +CONVERT(NVARCHAR(20),@RuleId)+N'|'+CONVERT(NVARCHAR(36),NEWID());
        END;
    END
    ELSE IF @Entity=N'Allowed'
    BEGIN
        IF @Operation NOT IN('I','D') OR @RuleId IS NULL
           OR NOT EXISTS(SELECT 1 FROM dbo.Lead_Promotion_Validation_Rule WHERE RuleId=@RuleId)
           OR NULLIF(@PromotionName,N'') IS NULL
           OR NOT EXISTS(SELECT 1 FROM dbo.Lead_Promotion_master WHERE PromotionName=@PromotionName)
        BEGIN
            RAISERROR('An allowed promotion must reference an existing rule and canonical promotion key.',16,1);
            RETURN;
        END;
        IF @Operation='I' AND EXISTS
            (SELECT 1 FROM dbo.Lead_Promotion_Validation_Allowed WHERE RuleId=@RuleId AND PromotionName=@PromotionName)
        BEGIN
            RAISERROR('This promotion is already allowed by the selected rule.',16,1);
            RETURN;
        END;
        IF @Operation='D'
        BEGIN
            SELECT @OldValues=(SELECT RuleId,PromotionName
                FROM dbo.Lead_Promotion_Validation_Allowed
                WHERE RuleId=@RuleId AND PromotionName=@PromotionName
                FOR XML PATH('Record'),ELEMENTS XSINIL,TYPE);
            IF @OldValues IS NULL
            BEGIN
                RAISERROR('The allowed promotion no longer exists for this rule.',16,1);
                RETURN;
            END;
        END;
        SET @MasterKey=N'V|A|'+CONVERT(NVARCHAR(20),@RuleId)+N'|'+@PromotionName;
    END
    ELSE
    BEGIN
        RAISERROR('Select a supported promotion condition entity.',16,1);
        RETURN;
    END;

    BEGIN TRY
        BEGIN TRANSACTION;
        IF EXISTS(SELECT 1 FROM dbo.Lead_Fee_Master_Request WITH(UPDLOCK,HOLDLOCK)
            WHERE MasterType='V' AND MasterKey=@MasterKey AND StatusCode='P')
        BEGIN
            ROLLBACK TRANSACTION;
            RAISERROR('A pending request already exists for this promotion condition.',16,1);
            RETURN;
        END;
        INSERT dbo.Lead_Fee_Master_Request
            (MasterType,Operation,MasterKey,OldValues,NewValues,MakerLoginId,MakerRemarks)
        VALUES('V',@Operation,@MasterKey,@OldValues,@NewValues,@MakerLoginId,ISNULL(@MakerRemarks,N''));
        SET @RequestId=SCOPE_IDENTITY();
        INSERT dbo.Lead_Fee_Master_Audit(RequestId,ActionName,ActionBy,OldValues,NewValues,Remarks)
        VALUES(@RequestId,'SUBMITTED',@MakerLoginId,@OldValues,@NewValues,@MakerRemarks);
        COMMIT TRANSACTION;
    END TRY
    BEGIN CATCH
        IF XACT_STATE()<>0 ROLLBACK TRANSACTION;
        DECLARE @SubmitError NVARCHAR(4000),@SubmitSeverity INT,@SubmitState INT;
        SELECT @SubmitError=ERROR_MESSAGE(),@SubmitSeverity=ERROR_SEVERITY(),@SubmitState=ERROR_STATE();
        RAISERROR('%s',@SubmitSeverity,@SubmitState,@SubmitError);
        RETURN;
    END CATCH;
END;
GO

IF OBJECT_ID(N'dbo.Proc_LeadPromotionCondition_Apply',N'P') IS NOT NULL
    DROP PROCEDURE dbo.Proc_LeadPromotionCondition_Apply;
GO
CREATE PROCEDURE dbo.Proc_LeadPromotionCondition_Apply
    @Operation CHAR(1),@NewValues XML,@CheckerLoginId NVARCHAR(100)
WITH EXECUTE AS OWNER
AS
BEGIN
    SET NOCOUNT ON;
    DECLARE @Entity NVARCHAR(20)=@NewValues.value('string((/Record/Entity)[1])','NVARCHAR(20)'),
        @RuleId INT=CONVERT(INT,NULLIF(@NewValues.value('string((/Record/RuleId)[1])','NVARCHAR(20)'),N'')),
        @ConditionId INT=CONVERT(INT,NULLIF(@NewValues.value('string((/Record/ConditionId)[1])','NVARCHAR(20)'),N'')),
        @RuleName NVARCHAR(200)=LTRIM(RTRIM(@NewValues.value('string((/Record/RuleName)[1])','NVARCHAR(200)'))),
        @PromotionName NVARCHAR(200)=LTRIM(RTRIM(@NewValues.value('string((/Record/PromotionName)[1])','NVARCHAR(200)'))),
        @ConditionGroup INT=CONVERT(INT,NULLIF(@NewValues.value('string((/Record/ConditionGroup)[1])','NVARCHAR(20)'),N'')),
        @ConditionSequence INT=CONVERT(INT,NULLIF(@NewValues.value('string((/Record/ConditionSequence)[1])','NVARCHAR(20)'),N'')),
        @SourceSchema SYSNAME=@NewValues.value('string((/Record/SourceSchema)[1])','NVARCHAR(128)'),
        @SourceTable SYSNAME=@NewValues.value('string((/Record/SourceTable)[1])','NVARCHAR(128)'),
        @LeadKeyColumn SYSNAME=@NewValues.value('string((/Record/LeadKeyColumn)[1])','NVARCHAR(128)'),
        @SourceField SYSNAME=@NewValues.value('string((/Record/SourceField)[1])','NVARCHAR(128)'),
        @ExpectedValue NVARCHAR(4000)=@NewValues.value('string((/Record/ExpectedValue)[1])','NVARCHAR(4000)'),
        @RuleErrorMessage NVARCHAR(1000)=@NewValues.value('string((/Record/ErrorMessage)[1])','NVARCHAR(1000)'),
        @IsEnabled BIT=CONVERT(BIT,NULLIF(@NewValues.value('string((/Record/IsEnabled)[1])','NVARCHAR(10)'),N'')),
        @SourceConditionId INT=CONVERT(INT,NULLIF(@NewValues.value('string((/Record/SourceConditionId)[1])','NVARCHAR(20)'),N''));

    IF @Entity=N'Rule' AND @Operation IN('I','U')
    BEGIN
        DECLARE @ApprovedRuleConditions TABLE
        (
            RowNumber INT IDENTITY(1,1) NOT NULL,
            ConditionGroup INT NULL,ConditionSequence INT NULL,SourceSchema SYSNAME NULL,
            SourceTable SYSNAME NULL,LeadKeyColumn SYSNAME NULL,SourceField SYSNAME NULL,
            ExpectedValue NVARCHAR(4000) NULL
        );
        DECLARE @ApprovedRuleAllowed TABLE(RowNumber INT IDENTITY(1,1) NOT NULL,PromotionName NVARCHAR(200) NULL);
        INSERT @ApprovedRuleConditions
            (ConditionGroup,ConditionSequence,SourceSchema,SourceTable,LeadKeyColumn,SourceField,ExpectedValue)
        SELECT
            NULLIF(C.value('(ConditionGroup/text())[1]','NVARCHAR(20)'),N''),
            NULLIF(C.value('(ConditionSequence/text())[1]','NVARCHAR(20)'),N''),
            NULLIF(C.value('(SourceSchema/text())[1]','NVARCHAR(128)'),N''),
            NULLIF(C.value('(SourceTable/text())[1]','NVARCHAR(128)'),N''),
            NULLIF(C.value('(LeadKeyColumn/text())[1]','NVARCHAR(128)'),N''),
            NULLIF(C.value('(SourceField/text())[1]','NVARCHAR(128)'),N''),
            NULLIF(LTRIM(RTRIM(C.value('(ExpectedValue/text())[1]','NVARCHAR(4000)'))),N'')
        FROM @NewValues.nodes('/Record/Conditions/Condition') AS X(C);
        INSERT @ApprovedRuleAllowed(PromotionName)
        SELECT NULLIF(LTRIM(RTRIM(P.value('(PromotionName/text())[1]','NVARCHAR(200)'))),N'')
        FROM @NewValues.nodes('/Record/AllowedPromotions/Promotion') AS X(P);

        IF NULLIF(@RuleName,N'') IS NULL OR NULLIF(LTRIM(RTRIM(@RuleErrorMessage)),N'') IS NULL
           OR @IsEnabled IS NULL
           OR (@Operation='I' AND @RuleId IS NOT NULL)
           OR (@Operation='U' AND (@RuleId IS NULL OR NOT EXISTS
                (SELECT 1 FROM dbo.Lead_Promotion_Validation_Rule WHERE RuleId=@RuleId)))
           OR EXISTS(SELECT 1 FROM dbo.Lead_Promotion_Validation_Rule WITH(UPDLOCK,HOLDLOCK)
                WHERE RuleName=@RuleName AND (@RuleId IS NULL OR RuleId<>@RuleId))
        BEGIN
            RAISERROR('The validation rule is invalid, missing, or its name already exists.',16,1);
            RETURN;
        END;
        IF @IsEnabled=1 AND (NOT EXISTS(SELECT 1 FROM @ApprovedRuleConditions)
            OR NOT EXISTS(SELECT 1 FROM @ApprovedRuleAllowed))
        BEGIN
            RAISERROR('An enabled validation rule requires at least one condition and one allowed promotion.',16,1);
            RETURN;
        END;
        IF EXISTS
        (
            SELECT 1 FROM @ApprovedRuleConditions C
            WHERE C.ConditionGroup IS NULL OR C.ConditionGroup<1
               OR C.ConditionSequence IS NULL OR C.ConditionSequence<1
               OR C.SourceSchema IS NULL OR C.SourceTable IS NULL
               OR C.LeadKeyColumn IS NULL OR C.SourceField IS NULL
               OR C.ExpectedValue IS NULL
               OR NOT EXISTS
               (
                   SELECT 1
                   FROM sys.tables T
                   INNER JOIN sys.schemas S ON S.schema_id=T.schema_id
                   WHERE S.name=C.SourceSchema AND T.name=C.SourceTable
                     AND EXISTS(SELECT 1 FROM sys.columns KC WHERE KC.object_id=T.object_id AND KC.name=C.LeadKeyColumn)
                     AND EXISTS(SELECT 1 FROM sys.columns FC WHERE FC.object_id=T.object_id AND FC.name=C.SourceField)
               )
        ) OR EXISTS
        (
            SELECT 1 FROM @ApprovedRuleConditions A
            INNER JOIN @ApprovedRuleConditions B ON B.RowNumber>A.RowNumber
                AND B.ConditionGroup=A.ConditionGroup AND B.ConditionSequence=A.ConditionSequence
                AND (B.SourceSchema<>A.SourceSchema OR B.SourceTable<>A.SourceTable
                    OR B.LeadKeyColumn<>A.LeadKeyColumn OR B.SourceField<>A.SourceField)
        )
        BEGIN
            RAISERROR('The approved rule contains invalid conditions or inconsistent source fields.',16,1);
            RETURN;
        END;
        IF EXISTS
        (
            SELECT 1 FROM @ApprovedRuleAllowed A
            WHERE A.PromotionName IS NULL
               OR NOT EXISTS(SELECT 1 FROM dbo.Lead_Promotion_master P WHERE P.PromotionName=A.PromotionName)
        ) OR EXISTS
        (
            SELECT 1 FROM @ApprovedRuleAllowed A
            INNER JOIN @ApprovedRuleAllowed B ON B.RowNumber>A.RowNumber AND B.PromotionName=A.PromotionName
        )
        BEGIN
            RAISERROR('The approved rule contains an invalid or duplicate allowed promotion.',16,1);
            RETURN;
        END;

        IF @Operation='I'
        BEGIN
            INSERT dbo.Lead_Promotion_Validation_Rule(RuleName,ErrorMessage,IsEnabled)
            VALUES(@RuleName,@RuleErrorMessage,@IsEnabled);
            SET @RuleId=SCOPE_IDENTITY();
        END
        ELSE
        BEGIN
            UPDATE dbo.Lead_Promotion_Validation_Rule
            SET RuleName=@RuleName,ErrorMessage=@RuleErrorMessage,IsEnabled=@IsEnabled
            WHERE RuleId=@RuleId;
            IF @@ROWCOUNT<>1 RAISERROR('The validation rule changed after submission.',16,1);
            DELETE dbo.Lead_Promotion_Validation_Condition WHERE RuleId=@RuleId;
            DELETE dbo.Lead_Promotion_Validation_Allowed WHERE RuleId=@RuleId;
        END;
        INSERT dbo.Lead_Promotion_Validation_Condition
            (RuleId,ConditionGroup,ConditionSequence,SourceSchema,SourceTable,
             LeadKeyColumn,SourceField,ExpectedValue)
        SELECT @RuleId,ConditionGroup,ConditionSequence,SourceSchema,SourceTable,
            LeadKeyColumn,SourceField,ExpectedValue
        FROM @ApprovedRuleConditions;
        INSERT dbo.Lead_Promotion_Validation_Allowed(RuleId,PromotionName)
        SELECT @RuleId,PromotionName FROM @ApprovedRuleAllowed;
        RETURN;
    END;

    IF @Entity=N'Condition'
    BEGIN
        IF @RuleId IS NULL OR NOT EXISTS
            (SELECT 1 FROM dbo.Lead_Promotion_Validation_Rule WHERE RuleId=@RuleId)
        BEGIN
            RAISERROR('The selected validation rule no longer exists.',16,1);
            RETURN;
        END;
        IF @Operation='D'
        BEGIN
            IF EXISTS(SELECT 1 FROM dbo.Lead_Promotion_Validation_Rule
                WHERE RuleId=@RuleId AND IsEnabled=1)
               AND (SELECT COUNT(*) FROM dbo.Lead_Promotion_Validation_Condition WHERE RuleId=@RuleId)<=1
            BEGIN
                RAISERROR('The final condition of an enabled rule cannot be deleted. Keep a condition or disable the rule through an approved deployment.',16,1);
                RETURN;
            END;
            DELETE dbo.Lead_Promotion_Validation_Condition
            WHERE ConditionId=@ConditionId AND RuleId=@RuleId;
            IF @@ROWCOUNT<>1 RAISERROR('The condition changed after submission.',16,1);
            RETURN;
        END;
        IF @Operation NOT IN('I','C') OR @ConditionGroup IS NULL OR @ConditionGroup<1
           OR @ConditionSequence IS NULL OR @ConditionSequence<1
           OR NULLIF(@SourceSchema,N'') IS NULL OR NULLIF(@SourceTable,N'') IS NULL
           OR NULLIF(@LeadKeyColumn,N'') IS NULL OR NULLIF(@SourceField,N'') IS NULL
           OR @ExpectedValue IS NULL
        BEGIN
            RAISERROR('The proposed condition is incomplete or invalid.',16,1);
            RETURN;
        END;
        IF @Operation='C' AND NOT EXISTS
            (SELECT 1 FROM dbo.Lead_Promotion_Validation_Condition
             WHERE ConditionId=@SourceConditionId AND RuleId=@RuleId)
        BEGIN
            RAISERROR('The source condition for cloning no longer exists.',16,1);
            RETURN;
        END;
        IF OBJECT_ID(QUOTENAME(@SourceSchema)+N'.'+QUOTENAME(@SourceTable),N'U') IS NULL
           OR NOT EXISTS
           (
               SELECT 1 FROM sys.columns ColumnInfo
               INNER JOIN sys.objects TableInfo ON TableInfo.object_id=ColumnInfo.object_id
               INNER JOIN sys.schemas SchemaInfo ON SchemaInfo.schema_id=TableInfo.schema_id
               WHERE SchemaInfo.name=@SourceSchema AND TableInfo.name=@SourceTable
                 AND ColumnInfo.name IN(@LeadKeyColumn,@SourceField)
               GROUP BY TableInfo.object_id
               HAVING COUNT(DISTINCT ColumnInfo.name)=CASE WHEN @LeadKeyColumn=@SourceField THEN 1 ELSE 2 END
           )
        BEGIN
            RAISERROR('The condition source table or configured columns do not exist.',16,1);
            RETURN;
        END;
        IF EXISTS
        (
            SELECT 1 FROM dbo.Lead_Promotion_Validation_Condition
            WHERE RuleId=@RuleId AND ConditionGroup=@ConditionGroup
              AND ConditionSequence=@ConditionSequence
              AND (SourceSchema<>@SourceSchema OR SourceTable<>@SourceTable
                   OR LeadKeyColumn<>@LeadKeyColumn OR SourceField<>@SourceField)
        )
        BEGIN
            RAISERROR('Conditions with the same group and sequence must use the same source field.',16,1);
            RETURN;
        END;
        INSERT dbo.Lead_Promotion_Validation_Condition
            (RuleId,ConditionGroup,ConditionSequence,SourceSchema,SourceTable,
             LeadKeyColumn,SourceField,ExpectedValue)
        VALUES(@RuleId,@ConditionGroup,@ConditionSequence,@SourceSchema,@SourceTable,
            @LeadKeyColumn,@SourceField,@ExpectedValue);
        RETURN;
    END;

    IF @Entity=N'Allowed'
    BEGIN
        IF @RuleId IS NULL OR NULLIF(@PromotionName,N'') IS NULL
           OR NOT EXISTS(SELECT 1 FROM dbo.Lead_Promotion_Validation_Rule WHERE RuleId=@RuleId)
           OR NOT EXISTS(SELECT 1 FROM dbo.Lead_Promotion_master WHERE PromotionName=@PromotionName)
        BEGIN
            RAISERROR('The allowed promotion must reference an existing rule and canonical promotion key.',16,1);
            RETURN;
        END;
        IF @Operation='I'
        BEGIN
            IF EXISTS(SELECT 1 FROM dbo.Lead_Promotion_Validation_Allowed WITH(UPDLOCK,HOLDLOCK)
                WHERE RuleId=@RuleId AND PromotionName=@PromotionName)
            BEGIN
                RAISERROR('This promotion is already allowed by the selected rule.',16,1);
                RETURN;
            END;
            INSERT dbo.Lead_Promotion_Validation_Allowed(RuleId,PromotionName)
            VALUES(@RuleId,@PromotionName);
            RETURN;
        END;
        IF @Operation='D'
        BEGIN
            DELETE dbo.Lead_Promotion_Validation_Allowed
            WHERE RuleId=@RuleId AND PromotionName=@PromotionName;
            IF @@ROWCOUNT<>1 RAISERROR('The allowed promotion changed after submission.',16,1);
            RETURN;
        END;
    END;
    RAISERROR('The approved request contains an unsupported promotion condition operation.',16,1);
END;
GO

DENY EXECUTE ON dbo.Proc_LeadPromotionCondition_Apply TO public;
GO

IF OBJECT_ID(N'dbo.Proc_LeadFeeMaster_Check',N'P') IS NOT NULL DROP PROCEDURE dbo.Proc_LeadFeeMaster_Check;
GO
CREATE PROCEDURE dbo.Proc_LeadFeeMaster_Check
    @RequestId BIGINT,@CheckerLoginId NVARCHAR(100),@Decision CHAR(1),@Remarks NVARCHAR(1000),
    @DisallowPromotion BIT=0
AS
BEGIN
    SET NOCOUNT ON;
    SET XACT_ABORT ON;
    IF @Decision NOT IN ('A','R') OR NULLIF(LTRIM(RTRIM(@CheckerLoginId)),N'') IS NULL
       OR NULLIF(LTRIM(RTRIM(@Remarks)),N'') IS NULL
    BEGIN
        RAISERROR('A valid checker decision, checker ID, and remarks are required.',16,1);
        RETURN;
    END;

    DECLARE @MasterType CHAR(1),@Operation CHAR(1),@TargetSRNO INT,@MakerLoginId NVARCHAR(100),
        @StatusCode CHAR(1),@OldValues XML,@NewValues XML,@PromotionKey NVARCHAR(200),
        @PromotionName NVARCHAR(200),@RenameFromKey NVARCHAR(200),@PromotionStatus NCHAR(1),
        @Discount DECIMAL(20,4),@StartDate DATE,@EndDate DATE,@NewSRNO INT,
        @OldProductType NVARCHAR(300),@OldProductSubType NVARCHAR(300),
        @OldResidencyType NVARCHAR(200),@OldStaff NVARCHAR(200);
    BEGIN TRY
        BEGIN TRANSACTION;
        SELECT @MasterType=MasterType,@Operation=Operation,@TargetSRNO=TargetSRNO,
            @OldProductType=OldProductType,@OldProductSubType=OldProductSubType,
            @OldResidencyType=OldResidencyType,@OldStaff=OldStaff,
            @MakerLoginId=MakerLoginId,@StatusCode=StatusCode,@OldValues=OldValues,@NewValues=NewValues
        FROM dbo.Lead_Fee_Master_Request WITH(UPDLOCK,HOLDLOCK)
        WHERE RequestId=@RequestId;
        IF @StatusCode IS NULL OR @StatusCode<>'P'
            RAISERROR('The request is missing or is no longer pending.',16,1);
        IF @MasterType NOT IN('P','F','V')
            RAISERROR('The selected request has an unsupported master type.',16,1);
        IF @DisallowPromotion=1 AND @MasterType IN('P','V')
            RAISERROR('Promotion Setup and Promotion Condition decisions are disabled in this read-only Checker page.',16,1);
        IF @MakerLoginId=@CheckerLoginId
            RAISERROR('The maker cannot approve or reject their own request.',16,1);

        IF @Decision='A' AND @MasterType='P'
        BEGIN
            SET @PromotionKey=LTRIM(RTRIM(@NewValues.value('string((/Record/PromotionKey)[1])','NVARCHAR(200)')));
            SET @PromotionName=LTRIM(RTRIM(@NewValues.value('string((/Record/PromotionName)[1])','NVARCHAR(200)')));
            SET @RenameFromKey=NULLIF(LTRIM(RTRIM(@NewValues.value('string((/Record/RenameFromKey)[1])','NVARCHAR(200)'))),N'');
            SET @PromotionStatus=COALESCE(NULLIF(@NewValues.value('string((/Record/PromotionStatus)[1])','NCHAR(1)'),N''),
                NULLIF(@NewValues.value('string((/Record/MasterStatus)[1])','NCHAR(1)'),N''));
            SET @PromotionStatus=CASE WHEN @PromotionStatus=N'A' THEN N'A' ELSE N'I' END;
            SET @Discount=COALESCE(CONVERT(DECIMAL(20,4),NULLIF(@NewValues.value('string((/Record/DiscountPerc)[1])','NVARCHAR(100)'),N'')),0);
            SET @StartDate=CONVERT(DATE,NULLIF(@NewValues.value('string((/Record/StartDate)[1])','NVARCHAR(30)'),N''),23);
            SET @EndDate=CONVERT(DATE,NULLIF(@NewValues.value('string((/Record/EndDate)[1])','NVARCHAR(30)'),N''),23);
            IF @PromotionKey=N'' OR @PromotionName=N'' OR @Discount NOT BETWEEN 0 AND 100
                RAISERROR('Promotion values are invalid.',16,1);
            IF @StartDate IS NOT NULL AND @EndDate IS NOT NULL AND @StartDate>@EndDate
                RAISERROR('Promotion end date must be on or after start date.',16,1);
            IF @Operation='I'
            BEGIN
                IF ISNULL(@TargetSRNO,0)<>0 OR EXISTS
                    (SELECT 1 FROM dbo.Lead_Promotion_master WITH(UPDLOCK,HOLDLOCK) WHERE PromotionName=@PromotionKey)
                    RAISERROR('The promotion key already exists or the new request is invalid.',16,1);
                IF @RenameFromKey IS NOT NULL AND NOT EXISTS
                    (SELECT 1 FROM dbo.Lead_Promotion_master WITH(UPDLOCK,HOLDLOCK) WHERE PromotionName=@RenameFromKey)
                    RAISERROR('The promotion selected for rename no longer exists.',16,1);
                SELECT @NewSRNO=ISNULL(MAX(SRNO),0)+1
                FROM dbo.Lead_Promotion_master WITH(UPDLOCK,HOLDLOCK);
                INSERT dbo.Lead_Promotion_master
                    (SRNO,PromotionName,PromotionDisplayName,DiscountPerc,StartDate,EndDate,
                     Createdby_user,Createdon_date,Status,FEE_APV,FEE_Buyout,FEE_Cashout,FEE_Equity,
                     FEE_FV,FEE_MBRE,FEE_OPV,FEE_Topup,UsePromotionFeeRates,MIN_FEE,MAX_FEE,
                     MIN_FEE_RESIDENT,MIN_FEE_NON_RESIDENT,MAX_FEE_RESIDENT,MAX_FEE_NON_RESIDENT,
                     UsePromotionFeeLimits,SKIP_MASTER_DISCOUNT)
                VALUES
                    (@NewSRNO,@PromotionKey,@PromotionName,@Discount,@StartDate,@EndDate,
                     @CheckerLoginId,GETDATE(),@PromotionStatus,
                     CONVERT(DECIMAL(20,4),NULLIF(@NewValues.value('string((/Record/FEE_APV)[1])','NVARCHAR(100)'),N'')),
                     CONVERT(DECIMAL(20,4),NULLIF(@NewValues.value('string((/Record/FEE_Buyout)[1])','NVARCHAR(100)'),N'')),
                     CONVERT(DECIMAL(20,4),NULLIF(@NewValues.value('string((/Record/FEE_Cashout)[1])','NVARCHAR(100)'),N'')),
                     CONVERT(DECIMAL(20,4),NULLIF(@NewValues.value('string((/Record/FEE_Equity)[1])','NVARCHAR(100)'),N'')),
                     CONVERT(DECIMAL(20,4),NULLIF(@NewValues.value('string((/Record/FEE_FV)[1])','NVARCHAR(100)'),N'')),
                     CONVERT(DECIMAL(20,4),NULLIF(@NewValues.value('string((/Record/FEE_MBRE)[1])','NVARCHAR(100)'),N'')),
                     CONVERT(DECIMAL(20,4),NULLIF(@NewValues.value('string((/Record/FEE_OPV)[1])','NVARCHAR(100)'),N'')),
                     CONVERT(DECIMAL(20,4),NULLIF(@NewValues.value('string((/Record/FEE_Topup)[1])','NVARCHAR(100)'),N'')),
                     CONVERT(BIT,@NewValues.value('string((/Record/UsePromotionFeeRates)[1])','BIT')),
                     CONVERT(DECIMAL(20,2),NULLIF(@NewValues.value('string((/Record/MIN_FEE)[1])','NVARCHAR(100)'),N'')),
                     CONVERT(DECIMAL(20,2),NULLIF(@NewValues.value('string((/Record/MAX_FEE)[1])','NVARCHAR(100)'),N'')),
                     CONVERT(DECIMAL(20,2),NULLIF(@NewValues.value('string((/Record/MIN_FEE_RESIDENT)[1])','NVARCHAR(100)'),N'')),
                     CONVERT(DECIMAL(20,2),NULLIF(@NewValues.value('string((/Record/MIN_FEE_NON_RESIDENT)[1])','NVARCHAR(100)'),N'')),
                     CONVERT(DECIMAL(20,2),NULLIF(@NewValues.value('string((/Record/MAX_FEE_RESIDENT)[1])','NVARCHAR(100)'),N'')),
                     CONVERT(DECIMAL(20,2),NULLIF(@NewValues.value('string((/Record/MAX_FEE_NON_RESIDENT)[1])','NVARCHAR(100)'),N'')),
                     CONVERT(BIT,@NewValues.value('string((/Record/UsePromotionMasterFeeLimits)[1])','BIT')),
                     CONVERT(BIT,@NewValues.value('string((/Record/SkipMasterDiscount)[1])','BIT')));
                IF @RenameFromKey IS NOT NULL
                    UPDATE dbo.Lead_Promotion_master
                    SET Status=N'I',UpdatedBy_user=@CheckerLoginId,Updatedon_Date=GETDATE()
                    WHERE PromotionName=@RenameFromKey;
            END
            ELSE
            BEGIN
                IF ISNULL(@TargetSRNO,0)<=0 OR @RenameFromKey IS NOT NULL
                    RAISERROR('The promotion update request is invalid.',16,1);
                UPDATE dbo.Lead_Promotion_master
                SET PromotionDisplayName=@PromotionName,DiscountPerc=@Discount,StartDate=@StartDate,
                    EndDate=@EndDate,Status=@PromotionStatus,
                    FEE_APV=CONVERT(DECIMAL(20,4),NULLIF(@NewValues.value('string((/Record/FEE_APV)[1])','NVARCHAR(100)'),N'')),
                    FEE_Buyout=CONVERT(DECIMAL(20,4),NULLIF(@NewValues.value('string((/Record/FEE_Buyout)[1])','NVARCHAR(100)'),N'')),
                    FEE_Cashout=CONVERT(DECIMAL(20,4),NULLIF(@NewValues.value('string((/Record/FEE_Cashout)[1])','NVARCHAR(100)'),N'')),
                    FEE_Equity=CONVERT(DECIMAL(20,4),NULLIF(@NewValues.value('string((/Record/FEE_Equity)[1])','NVARCHAR(100)'),N'')),
                    FEE_FV=CONVERT(DECIMAL(20,4),NULLIF(@NewValues.value('string((/Record/FEE_FV)[1])','NVARCHAR(100)'),N'')),
                    FEE_MBRE=CONVERT(DECIMAL(20,4),NULLIF(@NewValues.value('string((/Record/FEE_MBRE)[1])','NVARCHAR(100)'),N'')),
                    FEE_OPV=CONVERT(DECIMAL(20,4),NULLIF(@NewValues.value('string((/Record/FEE_OPV)[1])','NVARCHAR(100)'),N'')),
                    FEE_Topup=CONVERT(DECIMAL(20,4),NULLIF(@NewValues.value('string((/Record/FEE_Topup)[1])','NVARCHAR(100)'),N'')),
                    UsePromotionFeeRates=CONVERT(BIT,@NewValues.value('string((/Record/UsePromotionFeeRates)[1])','BIT')),
                    MIN_FEE=CONVERT(DECIMAL(20,2),NULLIF(@NewValues.value('string((/Record/MIN_FEE)[1])','NVARCHAR(100)'),N'')),
                    MAX_FEE=CONVERT(DECIMAL(20,2),NULLIF(@NewValues.value('string((/Record/MAX_FEE)[1])','NVARCHAR(100)'),N'')),
                    MIN_FEE_RESIDENT=CONVERT(DECIMAL(20,2),NULLIF(@NewValues.value('string((/Record/MIN_FEE_RESIDENT)[1])','NVARCHAR(100)'),N'')),
                    MIN_FEE_NON_RESIDENT=CONVERT(DECIMAL(20,2),NULLIF(@NewValues.value('string((/Record/MIN_FEE_NON_RESIDENT)[1])','NVARCHAR(100)'),N'')),
                    MAX_FEE_RESIDENT=CONVERT(DECIMAL(20,2),NULLIF(@NewValues.value('string((/Record/MAX_FEE_RESIDENT)[1])','NVARCHAR(100)'),N'')),
                    MAX_FEE_NON_RESIDENT=CONVERT(DECIMAL(20,2),NULLIF(@NewValues.value('string((/Record/MAX_FEE_NON_RESIDENT)[1])','NVARCHAR(100)'),N'')),
                    UsePromotionFeeLimits=CONVERT(BIT,@NewValues.value('string((/Record/UsePromotionMasterFeeLimits)[1])','BIT')),
                    SKIP_MASTER_DISCOUNT=CONVERT(BIT,@NewValues.value('string((/Record/SkipMasterDiscount)[1])','BIT')),
                    UpdatedBy_user=@CheckerLoginId,Updatedon_Date=GETDATE()
                WHERE SRNO=@TargetSRNO AND PromotionName=@PromotionKey;
                IF @@ROWCOUNT<>1 RAISERROR('The promotion master row changed after submission.',16,1);
            END;
        END
        ELSE IF @Decision='A' AND @MasterType='F'
        BEGIN
            IF @Operation='I'
            BEGIN
                IF EXISTS(SELECT 1 FROM dbo.LEAD_ARR_FEE_MASTER WITH(UPDLOCK,HOLDLOCK)
                    WHERE PRODUCT_TYPE=@NewValues.value('string((/Record/PRODUCT_TYPE)[1])','NVARCHAR(300)')
                      AND Product_SubTYPE=@NewValues.value('string((/Record/Product_SubTYPE)[1])','NVARCHAR(300)')
                      AND Residency_Type=@NewValues.value('string((/Record/Residency_Type)[1])','NVARCHAR(200)')
                      AND Staff=@NewValues.value('string((/Record/Staff)[1])','NVARCHAR(20)'))
                    RAISERROR('The arrangement fee row already exists.',16,1);
                INSERT dbo.LEAD_ARR_FEE_MASTER
                    (PRODUCT_TYPE,Product_SubTYPE,Residency_Type,Staff,FEE_FV,FEE_OPV,FEE_APV,FEE_Buyout,
                     FEE_Topup,FEE_Equity,FEE_Cashout,FEE_MBRE,FEE_APP,FEE_ACC,MIN_FEE,MAX_FEE,
                     Status,CreatedBy_User,Createdon_Date,Is_VAT_Applicable)
                VALUES
                    (@NewValues.value('string((/Record/PRODUCT_TYPE)[1])','NVARCHAR(300)'),
                     @NewValues.value('string((/Record/Product_SubTYPE)[1])','NVARCHAR(300)'),
                     @NewValues.value('string((/Record/Residency_Type)[1])','NVARCHAR(200)'),
                     @NewValues.value('string((/Record/Staff)[1])','NVARCHAR(20)'),
                     CONVERT(DECIMAL(20,4),@NewValues.value('string((/Record/FEE_FV)[1])','NVARCHAR(100)')),
                     CONVERT(DECIMAL(20,4),@NewValues.value('string((/Record/FEE_OPV)[1])','NVARCHAR(100)')),
                     CONVERT(DECIMAL(20,4),@NewValues.value('string((/Record/FEE_APV)[1])','NVARCHAR(100)')),
                     CONVERT(DECIMAL(20,4),@NewValues.value('string((/Record/FEE_Buyout)[1])','NVARCHAR(100)')),
                     CONVERT(DECIMAL(20,4),@NewValues.value('string((/Record/FEE_Topup)[1])','NVARCHAR(100)')),
                     CONVERT(DECIMAL(20,4),@NewValues.value('string((/Record/FEE_Equity)[1])','NVARCHAR(100)')),
                     CONVERT(DECIMAL(20,4),@NewValues.value('string((/Record/FEE_Cashout)[1])','NVARCHAR(100)')),
                     CONVERT(DECIMAL(20,4),@NewValues.value('string((/Record/FEE_MBRE)[1])','NVARCHAR(100)')),
                     CONVERT(DECIMAL(20,2),@NewValues.value('string((/Record/FEE_APP)[1])','NVARCHAR(100)')),
                     CONVERT(DECIMAL(20,2),@NewValues.value('string((/Record/FEE_ACC)[1])','NVARCHAR(100)')),
                     CONVERT(DECIMAL(20,2),@NewValues.value('string((/Record/MIN_FEE)[1])','NVARCHAR(100)')),
                     CONVERT(DECIMAL(20,2),@NewValues.value('string((/Record/MAX_FEE)[1])','NVARCHAR(100)')),
                     @NewValues.value('string((/Record/Status)[1])','NCHAR(1)'),@CheckerLoginId,GETDATE(),
                     CONVERT(BIT,@NewValues.value('string((/Record/Is_VAT_Applicable)[1])','BIT')));
            END
            ELSE
            BEGIN
                UPDATE dbo.LEAD_ARR_FEE_MASTER
                SET FEE_FV=CONVERT(DECIMAL(20,4),@NewValues.value('string((/Record/FEE_FV)[1])','NVARCHAR(100)')),
                    FEE_OPV=CONVERT(DECIMAL(20,4),@NewValues.value('string((/Record/FEE_OPV)[1])','NVARCHAR(100)')),
                    FEE_APV=CONVERT(DECIMAL(20,4),@NewValues.value('string((/Record/FEE_APV)[1])','NVARCHAR(100)')),
                    FEE_Buyout=CONVERT(DECIMAL(20,4),@NewValues.value('string((/Record/FEE_Buyout)[1])','NVARCHAR(100)')),
                    FEE_Topup=CONVERT(DECIMAL(20,4),@NewValues.value('string((/Record/FEE_Topup)[1])','NVARCHAR(100)')),
                    FEE_Equity=CONVERT(DECIMAL(20,4),@NewValues.value('string((/Record/FEE_Equity)[1])','NVARCHAR(100)')),
                    FEE_Cashout=CONVERT(DECIMAL(20,4),@NewValues.value('string((/Record/FEE_Cashout)[1])','NVARCHAR(100)')),
                    FEE_MBRE=CONVERT(DECIMAL(20,4),@NewValues.value('string((/Record/FEE_MBRE)[1])','NVARCHAR(100)')),
                    FEE_APP=CONVERT(DECIMAL(20,2),@NewValues.value('string((/Record/FEE_APP)[1])','NVARCHAR(100)')),
                    FEE_ACC=CONVERT(DECIMAL(20,2),@NewValues.value('string((/Record/FEE_ACC)[1])','NVARCHAR(100)')),
                    MIN_FEE=CONVERT(DECIMAL(20,2),@NewValues.value('string((/Record/MIN_FEE)[1])','NVARCHAR(100)')),
                    MAX_FEE=CONVERT(DECIMAL(20,2),@NewValues.value('string((/Record/MAX_FEE)[1])','NVARCHAR(100)')),
                    Status=@NewValues.value('string((/Record/Status)[1])','NCHAR(1)'),
                    Is_VAT_Applicable=CONVERT(BIT,@NewValues.value('string((/Record/Is_VAT_Applicable)[1])','BIT')),
                    Updatedby_User=@CheckerLoginId,Updatedon_Date=GETDATE()
                WHERE PRODUCT_TYPE=@OldProductType AND Product_SubTYPE=@OldProductSubType
                  AND Residency_Type=@OldResidencyType AND Staff=@OldStaff;
                IF @@ROWCOUNT<>1 RAISERROR('The arrangement fee row changed after submission.',16,1);
            END;
        END;
        IF @Decision='A' AND @MasterType='V'
        BEGIN
            EXEC dbo.Proc_LeadPromotionCondition_Apply @Operation,@NewValues,@CheckerLoginId;
        END;

        UPDATE dbo.Lead_Fee_Master_Request
        SET StatusCode=@Decision,CheckerLoginId=@CheckerLoginId,CheckerRemarks=@Remarks,CheckedOn=SYSDATETIME()
        WHERE RequestId=@RequestId;
        INSERT dbo.Lead_Fee_Master_Audit(RequestId,ActionName,ActionBy,OldValues,NewValues,Remarks)
        VALUES(@RequestId,CASE WHEN @Decision='A' THEN 'APPROVED' ELSE 'REJECTED' END,
            @CheckerLoginId,@OldValues,@NewValues,@Remarks);
        COMMIT TRANSACTION;
    END TRY
    BEGIN CATCH
        IF XACT_STATE()<>0 ROLLBACK TRANSACTION;
        DECLARE @CheckerError NVARCHAR(4000),@CheckerSeverity INT,@CheckerState INT;
        SELECT @CheckerError=ERROR_MESSAGE(),@CheckerSeverity=ERROR_SEVERITY(),@CheckerState=ERROR_STATE();
        RAISERROR(@CheckerError,@CheckerSeverity,@CheckerState);
        RETURN;
    END CATCH;
END;
GO

IF OBJECT_ID(N'dbo.Proc_LeadFeePromotion_Check',N'P') IS NOT NULL DROP PROCEDURE dbo.Proc_LeadFeePromotion_Check;
GO
CREATE PROCEDURE dbo.Proc_LeadFeePromotion_Check
    @RequestId BIGINT,@CheckerLoginId NVARCHAR(100),@Decision CHAR(1),@Remarks NVARCHAR(1000),
    @DisallowPromotion BIT=0
AS
BEGIN
    SET NOCOUNT ON;
    DECLARE @MasterType CHAR(1);
    SELECT @MasterType=MasterType FROM dbo.Lead_Fee_Master_Request WHERE RequestId=@RequestId;
    IF @MasterType<>'P'
    BEGIN
        RAISERROR('The promotion request was not found.',16,1);
        RETURN;
    END;
    EXEC dbo.Proc_LeadFeeMaster_Check @RequestId,@CheckerLoginId,@Decision,@Remarks,@DisallowPromotion;
END;
GO

IF OBJECT_ID(N'dbo.Proc_LeadFeeMaster_CheckBulk',N'P') IS NOT NULL DROP PROCEDURE dbo.Proc_LeadFeeMaster_CheckBulk;
GO
CREATE PROCEDURE dbo.Proc_LeadFeeMaster_CheckBulk
    @RequestIds XML,@CheckerLoginId NVARCHAR(100),@Decision CHAR(1),@Remarks NVARCHAR(1000),
    @DisallowPromotion BIT=0
AS
BEGIN
    SET NOCOUNT ON;
    SET XACT_ABORT ON;
    IF @RequestIds IS NULL OR @RequestIds.exist('/Requests[1]/Request[1]')<>1
    BEGIN
        RAISERROR('Select at least one request for the bulk decision.',16,1);
        RETURN;
    END;
    DECLARE @Selected TABLE(RequestId BIGINT NOT NULL PRIMARY KEY);
    INSERT @Selected(RequestId)
    SELECT RequestNode.value('(text())[1]','BIGINT')
    FROM @RequestIds.nodes('/Requests/Request') AS RequestList(RequestNode);
    IF (SELECT COUNT(*) FROM @Selected)>500
    BEGIN
        RAISERROR('A bulk decision cannot contain more than 500 requests.',16,1);
        RETURN;
    END;
    IF @DisallowPromotion=1 AND EXISTS
    (
        SELECT 1 FROM @Selected Selected
        JOIN dbo.Lead_Fee_Master_Request Request ON Request.RequestId=Selected.RequestId
        WHERE Request.MasterType IN('P','V') AND Request.StatusCode='P'
    )
    BEGIN
        RAISERROR('Promotion Setup and Promotion Condition decisions are disabled in this read-only Checker page.',16,1);
        RETURN;
    END;
    DECLARE @RequestId BIGINT;
    DECLARE RequestCursor CURSOR LOCAL FAST_FORWARD FOR SELECT RequestId FROM @Selected ORDER BY RequestId;
    BEGIN TRY
        BEGIN TRANSACTION;
        OPEN RequestCursor;
        FETCH NEXT FROM RequestCursor INTO @RequestId;
        WHILE @@FETCH_STATUS=0
        BEGIN
            EXEC dbo.Proc_LeadFeeMaster_Check @RequestId,@CheckerLoginId,@Decision,@Remarks,@DisallowPromotion;
            FETCH NEXT FROM RequestCursor INTO @RequestId;
        END;
        CLOSE RequestCursor;
        DEALLOCATE RequestCursor;
        COMMIT TRANSACTION;
    END TRY
    BEGIN CATCH
        IF CURSOR_STATUS('local','RequestCursor')>=0 CLOSE RequestCursor;
        IF CURSOR_STATUS('local','RequestCursor')>-3 DEALLOCATE RequestCursor;
        IF XACT_STATE()<>0 ROLLBACK TRANSACTION;
        DECLARE @BulkError NVARCHAR(4000),@BulkSeverity INT,@BulkState INT;
        SELECT @BulkError=ERROR_MESSAGE(),@BulkSeverity=ERROR_SEVERITY(),@BulkState=ERROR_STATE();
        RAISERROR(@BulkError,@BulkSeverity,@BulkState);
        RETURN;
    END CATCH;
END;
GO

IF OBJECT_ID(N'dbo.Proc_LeadFeeMaster_GetPromotionRules',N'P') IS NOT NULL
    DROP PROCEDURE dbo.Proc_LeadFeeMaster_GetPromotionRules;
IF OBJECT_ID(N'dbo.Proc_LeadFeeMaster_Submit_FeeLegacy',N'P') IS NOT NULL
    DROP PROCEDURE dbo.Proc_LeadFeeMaster_Submit_FeeLegacy;
IF OBJECT_ID(N'dbo.Proc_LeadFeeMaster_Check_FeeLegacy',N'P') IS NOT NULL
    DROP PROCEDURE dbo.Proc_LeadFeeMaster_Check_FeeLegacy;
IF OBJECT_ID(N'dbo.Proc_LeadFeeMaster_GetRows_Legacy',N'P') IS NOT NULL
    DROP PROCEDURE dbo.Proc_LeadFeeMaster_GetRows_Legacy;
IF OBJECT_ID(N'dbo.Proc_LeadFeeMaster_GetFilterOptions_Legacy',N'P') IS NOT NULL
    DROP PROCEDURE dbo.Proc_LeadFeeMaster_GetFilterOptions_Legacy;
IF OBJECT_ID(N'dbo.Proc_LeadFeeMaster_GetRecord_Legacy',N'P') IS NOT NULL
    DROP PROCEDURE dbo.Proc_LeadFeeMaster_GetRecord_Legacy;
IF OBJECT_ID(N'dbo.vw_LeadFeePromotionMaster',N'V') IS NOT NULL
    DROP VIEW dbo.vw_LeadFeePromotionMaster;
IF OBJECT_ID(N'dbo.LEAD_ARR_FEE_PROMOTION_RULE_FILTER',N'U') IS NOT NULL
    DROP TABLE dbo.LEAD_ARR_FEE_PROMOTION_RULE_FILTER;
IF OBJECT_ID(N'dbo.LEAD_ARR_FEE_PROMOTION_RULE',N'U') IS NOT NULL
    DROP TABLE dbo.LEAD_ARR_FEE_PROMOTION_RULE;
IF OBJECT_ID(N'dbo.LEAD_ARR_FEE_PROMOTION_CONFIG',N'U') IS NOT NULL
    DROP TABLE dbo.LEAD_ARR_FEE_PROMOTION_CONFIG;
GO
