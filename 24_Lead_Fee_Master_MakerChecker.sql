USE [LMS_DEV]
GO
SET ANSI_NULLS ON
GO
SET QUOTED_IDENTIFIER ON
GO
SET XACT_ABORT ON
GO

/*
Promotion configuration is stored only in dbo.Lead_Promotion_master.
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
        CASE MasterType WHEN 'P' THEN N'Promotion Setup' ELSE N'Arrangement Fee Master' END AS MasterName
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
        CASE MasterType WHEN 'P' THEN N'Promotion Setup' ELSE N'Arrangement Fee Master' END AS MasterName
    FROM dbo.Lead_Fee_Master_Request WHERE RequestId=@RequestId;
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
    DECLARE @MinFee DECIMAL(20,2),@MaxFee DECIMAL(20,2);
    SET @MinFee=CONVERT(DECIMAL(20,2),NULLIF(@NewValues.value('string((/Record/MIN_FEE)[1])','NVARCHAR(100)'),N''));
    SET @MaxFee=CONVERT(DECIMAL(20,2),NULLIF(@NewValues.value('string((/Record/MAX_FEE)[1])','NVARCHAR(100)'),N''));
    IF (@NewValues.value('string((/Record/MIN_FEE)[1])','NVARCHAR(100)')<>N'' AND @MinFee IS NULL)
       OR (@NewValues.value('string((/Record/MAX_FEE)[1])','NVARCHAR(100)')<>N'' AND @MaxFee IS NULL)
       OR @MinFee<0 OR @MaxFee<0 OR (@MinFee IS NOT NULL AND @MaxFee IS NOT NULL AND @MinFee>@MaxFee)
    BEGIN
        RAISERROR('Promotion minimum and maximum fees are invalid.',16,1);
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
            UsePromotionFeeRates,MIN_FEE,MAX_FEE,UsePromotionFeeLimits,SKIP_MASTER_DISCOUNT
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
        IF @MasterType NOT IN('P','F')
            RAISERROR('Only Promotion Setup and Arrangement Fee Master requests can be checked.',16,1);
        IF @DisallowPromotion=1 AND @MasterType='P'
            RAISERROR('Promotion Setup decisions are disabled in this read-only Checker page.',16,1);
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
        WHERE Request.MasterType='P' AND Request.StatusCode='P'
    )
    BEGIN
        RAISERROR('Promotion Setup decisions are disabled in this read-only Checker page.',16,1);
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
