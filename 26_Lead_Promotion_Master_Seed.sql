USE [LMS_DEV]
GO
SET NOCOUNT ON;
SET XACT_ABORT ON;
GO

/*
Loads the promotions listed in Requirement\Promotion_Discount_Source_Comparison.csv
into dbo.Lead_Promotion_master. Run after SQL\24_Lead_Fee_Master_MakerChecker.sql.

Existing matching rows have their display name and promotion configuration set
from the comparison CSV; their Status and effective dates are preserved. New rows
are inserted Active as requested. The CSV does not specify dates.

The CSV is the allowlist for promotion master rows. Residency-specific fee differences
use separate promotion rows with their own MIN_FEE/MAX_FEE and dynamic validation rules.
*/
IF OBJECT_ID(N'dbo.Lead_Promotion_master',N'U') IS NULL
BEGIN
    RAISERROR('Deploy SQL\24_Lead_Fee_Master_MakerChecker.sql before loading promotion master data.',16,1);
    RETURN;
END;
IF COL_LENGTH(N'dbo.Lead_Promotion_master',N'PromotionDisplayName') IS NULL
BEGIN
    RAISERROR('The promotion display-name migration is missing.',16,1);
    RETURN;
END;
IF COL_LENGTH(N'dbo.Lead_Promotion_master',N'MAX_FEE_RESIDENT') IS NOT NULL
   OR COL_LENGTH(N'dbo.Lead_Promotion_master',N'MAX_FEE_NON_RESIDENT') IS NOT NULL
   OR COL_LENGTH(N'dbo.Lead_Promotion_master',N'MIN_FEE_RESIDENT') IS NOT NULL
   OR COL_LENGTH(N'dbo.Lead_Promotion_master',N'MIN_FEE_NON_RESIDENT') IS NOT NULL
   OR OBJECT_ID(N'dbo.Lead_Promotion_Validation_Rule',N'U') IS NULL
   OR OBJECT_ID(N'dbo.Lead_Promotion_Validation_Condition',N'U') IS NULL
   OR OBJECT_ID(N'dbo.Lead_Promotion_Validation_Allowed',N'U') IS NULL
BEGIN
    RAISERROR('Run the updated SQL\24_Lead_Fee_Master_MakerChecker.sql migration first.',16,1);
    RETURN;
END;
IF COL_LENGTH(N'dbo.lead_details',N'Lead_Source_OF_Submission') IS NULL
   OR COL_LENGTH(N'dbo.LEAD_DETAILS_FINANCE',N'Lead_Product') IS NULL
   OR COL_LENGTH(N'dbo.lead_details',N'CUSTOMER_RES_TYPE') IS NULL
   OR COL_LENGTH(N'dbo.LEAD_DETAILS_FINANCE',N'lead_fin_promotiontype') IS NULL
   OR COL_LENGTH(N'dbo.LEAD_DETAILS_FINANCE',N'lead_no') IS NULL
   OR COL_LENGTH(N'dbo.lead_details',N'lead_no') IS NULL
BEGIN
    RAISERROR('Aggregator promotion validation requires lead_no and the configured source/product columns.',16,1);
    RETURN;
END;

DECLARE @PromotionSeeds TABLE
(
    PromotionKey NVARCHAR(200) NOT NULL PRIMARY KEY,
    PromotionDisplayName NVARCHAR(200) NOT NULL,
    ApplyConfiguration BIT NOT NULL DEFAULT(0),
    DiscountPerc DECIMAL(20,4) NULL,
    UsePromotionFeeRates BIT NULL,
    FEE_APV DECIMAL(20,4) NULL,
    FEE_Buyout DECIMAL(20,4) NULL,
    FEE_Cashout DECIMAL(20,4) NULL,
    FEE_Equity DECIMAL(20,4) NULL,
    FEE_FV DECIMAL(20,4) NULL,
    FEE_MBRE DECIMAL(20,4) NULL,
    FEE_OPV DECIMAL(20,4) NULL,
    FEE_Topup DECIMAL(20,4) NULL,
    UsePromotionFeeLimits BIT NULL,
    MIN_FEE DECIMAL(20,2) NULL,
    MAX_FEE DECIMAL(20,2) NULL,
    SKIP_MASTER_DISCOUNT BIT NULL
);

INSERT @PromotionSeeds(PromotionKey,PromotionDisplayName)
VALUES
    (N'Aayan Promotion',N'Aayan Promotion'),
    (N'Abu Dhabi Promotion',N'Abu Dhabi Promotion'),
    (N'Aggregator-Equity Release-Standard',N'Aggregator-Equity Release-Standard'),
    (N'Aggregator-NSTL-Equity Release',N'Aggregator-NSTL-Equity Release'),
    (N'Aggregator-STL-Equity Release',N'Aggregator-STL-Equity Release'),
    (N'Al Dar Properties Promotion',N'Al Dar Properties Promotion'),
    (N'APC Promotion',N'APC Promotion'),
    (N'ARADA Promotion',N'ARADA Promotion'),
    (N'Azizi Developments Promotion',N'Azizi Developments Promotion'),
    (N'BADR OPF Promotion',N'BADR OPF Promotion'),
    (N'BADR Promotion',N'BADR Promotion'),
    (N'Bloom Holding Promotion',N'Bloom Holding Promotion'),
    (N'Bloom Holdings Promotion',N'Bloom Holdings Promotion'),
    (N'Buyouts - Evaluation Fee Waived',N'Buyouts - Evaluation Fee Waived'),
    (N'Credit Zone Mortgage Broker Promotion',N'Credit Zone Mortgage Broker Promotion'),
    (N'DEYAAR Promotion',N'DEYAAR Promotion'),
    (N'Dhafir Development and Contracting Promotion',N'Dhafir Development and Contracting Promotion'),
    (N'DIB Sustainable NSTL Promotion',N'DIB Sustainable NSTL Promotion'),
    (N'DIB Sustainable STL Promotion',N'DIB Sustainable STL Promotion'),
    (N'Dubai South Properties Promotion',N'Dubai South Properties Promotion'),
    (N'GGICO Promotion',N'GGICO Promotion'),
    (N'Hamilton international mortgage consultant Promotion',N'Hamilton international mortgage consultant Promotion'),
    (N'Home Matters consultancy Promotion',N'Home Matters consultancy Promotion'),
    (N'Hydra Properties LLC Promotion',N'Hydra Properties LLC Promotion'),
    (N'IGO Property Development Promotion',N'IGO Property Development Promotion'),
    (N'Independent finance Promotion',N'Independent finance Promotion'),
    (N'LANTANA Promotion',N'LANTANA Promotion'),
    (N'Home Finance Plus',N'Home Finance Plus'),
    (N'Lion Mortgage consultants Promotion',N'Lion Mortgage consultants Promotion'),
    (N'Mumayaz Promotion',N'Mumayaz Promotion'),
    (N'Nakheel PJSC Promotion',N'Nakheel PJSC Promotion'),
    (N'Others',N'Others'),
    (N'Processing Fee Promotion',N'Processing Fee Promotion'),
    (N'Processing Fee Promotion 0.50%',N'Processing Fee Promotion 0.50%'),
    (N'Promotional Rate with Fees - NSTL',N'Promotional Rate with Fees - NSTL'),
    (N'Promotional Rate with Fees - STL',N'Promotional Rate with Fees - STL'),
    (N'SLS WoW Dubai Promotion',N'SLS WoW Dubai Promotion'),
    (N'TopUp Promotion',N'TopUp Promotion'),
    (N'Abu Dhabi Developers-Final Payment-100% Processing Fee Discount',N'Abu Dhabi Developers-Final Payment-100% Processing Fee Discount'),
    (N'Aggregator-GHP-Equity Release',N'Aggregator-GHP-Equity Release'),
    (N'GHP-NSTL-100% Processing Fee Discount (Resident)',N'GHP-NSTL-100% Processing Fee Discount (Resident)'),
    (N'GHP-NSTL-100% Processing Fee Discount (Non-Resident)',N'GHP-NSTL-100% Processing Fee Discount (Non-Resident)'),
    (N'GHP-STL-100% Processing Fee Discount (Resident)',N'GHP-STL-100% Processing Fee Discount (Resident)'),
    (N'GHP-STL-100% Processing Fee Discount (Non-Resident)',N'GHP-STL-100% Processing Fee Discount (Non-Resident)'),
    (N'Nest & Wajaha-50% Processing Fee Discount',N'Nest & Wajaha-50% Processing Fee Discount'),
    (N'NSTL-0.75% Processing Fee (Resident)',N'NSTL-0.75% Processing Fee (Resident)'),
    (N'Direct Customer-NSTL-Equity Release',N'Direct Customer-NSTL-Equity Release'),
    (N'STL-100% Processing Fee Discount (Resident)',N'STL-100% Processing Fee Discount (Resident)'),
    (N'STL-100% Processing Fee Discount (Non-Resident)',N'STL-100% Processing Fee Discount (Non-Resident)'),
    (N'NSTL-0.75% Processing Fee (Non-Resident)',N'NSTL-0.75% Processing Fee (Non-Resident)');

UPDATE @PromotionSeeds
SET ApplyConfiguration=1,DiscountPerc=100,SKIP_MASTER_DISCOUNT=0
WHERE PromotionKey IN
    (N'BADR OPF Promotion',N'BADR Promotion',N'Processing Fee Promotion',
     N'DIB Sustainable STL Promotion');

UPDATE @PromotionSeeds
SET ApplyConfiguration=1,DiscountPerc=50,SKIP_MASTER_DISCOUNT=0
WHERE PromotionKey IN
    (N'DIB Sustainable NSTL Promotion',N'Promotional Rate with Fees - NSTL');

UPDATE @PromotionSeeds
SET ApplyConfiguration=1,DiscountPerc=75,SKIP_MASTER_DISCOUNT=0,UsePromotionFeeLimits=1
WHERE PromotionKey=N'Promotional Rate with Fees - STL';

UPDATE @PromotionSeeds
SET ApplyConfiguration=1,UsePromotionFeeLimits=1
WHERE PromotionKey=N'Promotional Rate with Fees - NSTL';

UPDATE @PromotionSeeds
SET ApplyConfiguration=1,UsePromotionFeeRates=1,
    FEE_APV=0,FEE_Buyout=0,FEE_Cashout=0,FEE_Equity=0,FEE_FV=0,
    FEE_MBRE=0,FEE_OPV=0,FEE_Topup=0.50,
    UsePromotionFeeLimits=1,MIN_FEE=5000,SKIP_MASTER_DISCOUNT=1
WHERE PromotionKey=N'TopUp Promotion';

UPDATE @PromotionSeeds
SET ApplyConfiguration=1,DiscountPerc=25,SKIP_MASTER_DISCOUNT=0,
    UsePromotionFeeLimits=1,MIN_FEE=5000
WHERE PromotionKey=N'APC Promotion';

UPDATE @PromotionSeeds
SET ApplyConfiguration=1,DiscountPerc=100,SKIP_MASTER_DISCOUNT=0,
    UsePromotionFeeLimits=1,MIN_FEE=0,MAX_FEE=100000
WHERE PromotionKey=N'STL-100% Processing Fee Discount (Resident)';

UPDATE @PromotionSeeds
SET ApplyConfiguration=1,DiscountPerc=100,SKIP_MASTER_DISCOUNT=0,
    UsePromotionFeeLimits=1,MIN_FEE=0,MAX_FEE=999999999
WHERE PromotionKey=N'STL-100% Processing Fee Discount (Non-Resident)';

UPDATE @PromotionSeeds
SET ApplyConfiguration=1,UsePromotionFeeRates=1,FEE_FV=0.75,SKIP_MASTER_DISCOUNT=1,
    UsePromotionFeeLimits=1,MIN_FEE=5000,MAX_FEE=100000
WHERE PromotionKey=N'NSTL-0.75% Processing Fee (Resident)';

UPDATE @PromotionSeeds
SET ApplyConfiguration=1,UsePromotionFeeRates=1,FEE_FV=0.75,SKIP_MASTER_DISCOUNT=1,
    UsePromotionFeeLimits=1,MIN_FEE=5000,MAX_FEE=999999999
WHERE PromotionKey=N'NSTL-0.75% Processing Fee (Non-Resident)';

UPDATE @PromotionSeeds
SET ApplyConfiguration=1,DiscountPerc=100,SKIP_MASTER_DISCOUNT=0,
    UsePromotionFeeLimits=1,MAX_FEE=100000
WHERE PromotionKey IN
    (N'GHP-NSTL-100% Processing Fee Discount (Resident)',
     N'GHP-STL-100% Processing Fee Discount (Resident)');

UPDATE @PromotionSeeds
SET ApplyConfiguration=1,DiscountPerc=100,SKIP_MASTER_DISCOUNT=0,
    UsePromotionFeeLimits=1,MAX_FEE=999999999
WHERE PromotionKey IN
    (N'GHP-NSTL-100% Processing Fee Discount (Non-Resident)',
     N'GHP-STL-100% Processing Fee Discount (Non-Resident)');

UPDATE @PromotionSeeds
SET ApplyConfiguration=1,UsePromotionFeeRates=1,FEE_FV=0.75,FEE_Equity=1.25,
    SKIP_MASTER_DISCOUNT=1
WHERE PromotionKey=N'Direct Customer-NSTL-Equity Release';

UPDATE @PromotionSeeds
SET ApplyConfiguration=1,DiscountPerc=100,SKIP_MASTER_DISCOUNT=0
WHERE PromotionKey=N'Abu Dhabi Developers-Final Payment-100% Processing Fee Discount';

UPDATE @PromotionSeeds
SET ApplyConfiguration=1,DiscountPerc=50,SKIP_MASTER_DISCOUNT=0
WHERE PromotionKey=N'Nest & Wajaha-50% Processing Fee Discount';

UPDATE @PromotionSeeds
SET ApplyConfiguration=1,UsePromotionFeeRates=1,FEE_Equity=1.25,
    UsePromotionFeeLimits=1,MIN_FEE=5000,MAX_FEE=999999999,SKIP_MASTER_DISCOUNT=1
WHERE PromotionKey IN
    (N'Aggregator-Equity Release-Standard',N'Aggregator-STL-Equity Release',
     N'Aggregator-NSTL-Equity Release');

UPDATE @PromotionSeeds
SET FEE_FV=0.75
WHERE PromotionKey=N'Aggregator-NSTL-Equity Release';

UPDATE @PromotionSeeds
SET ApplyConfiguration=1,UsePromotionFeeRates=1,FEE_Equity=1.25,SKIP_MASTER_DISCOUNT=1
WHERE PromotionKey=N'Aggregator-GHP-Equity Release';

UPDATE @PromotionSeeds
SET ApplyConfiguration=1,UsePromotionFeeRates=1,FEE_FV=0.75,SKIP_MASTER_DISCOUNT=1
WHERE PromotionKey=N'Promotional Rate with Fees - NSTL';

BEGIN TRY
    BEGIN TRANSACTION;

    ;WITH DuplicatePromotionKeys AS
    (
        SELECT Master.SRNO,
            ROW_NUMBER() OVER
            (
                PARTITION BY Master.PromotionName
                ORDER BY CASE WHEN Master.Status=N'A' THEN 0 ELSE 1 END,Master.SRNO
            ) AS DuplicateSequence
        FROM dbo.Lead_Promotion_master Master WITH(UPDLOCK,HOLDLOCK)
        WHERE EXISTS
        (
            SELECT 1 FROM @PromotionSeeds Seed
            WHERE Seed.PromotionKey=Master.PromotionName
        )
    )
    DELETE FROM DuplicatePromotionKeys WHERE DuplicateSequence>1;

    UPDATE Master
    SET PromotionDisplayName=Seed.PromotionDisplayName,
        Status=N'A',
        UpdatedBy_user=N'SYSTEM',Updatedon_Date=GETDATE()
    FROM dbo.Lead_Promotion_master Master WITH(UPDLOCK,HOLDLOCK)
    JOIN @PromotionSeeds Seed ON Seed.PromotionKey=Master.PromotionName;

    UPDATE Master
    SET DiscountPerc=COALESCE(Seed.DiscountPerc,Master.DiscountPerc),
        UsePromotionFeeRates=COALESCE(Seed.UsePromotionFeeRates,Master.UsePromotionFeeRates),
        FEE_APV=Seed.FEE_APV,FEE_Buyout=Seed.FEE_Buyout,
        FEE_Cashout=Seed.FEE_Cashout,FEE_Equity=Seed.FEE_Equity,
        FEE_FV=Seed.FEE_FV,FEE_MBRE=Seed.FEE_MBRE,
        FEE_OPV=Seed.FEE_OPV,FEE_Topup=Seed.FEE_Topup,
        UsePromotionFeeLimits=COALESCE(Seed.UsePromotionFeeLimits,Master.UsePromotionFeeLimits),
        MIN_FEE=Seed.MIN_FEE,MAX_FEE=Seed.MAX_FEE,
        SKIP_MASTER_DISCOUNT=COALESCE(Seed.SKIP_MASTER_DISCOUNT,Master.SKIP_MASTER_DISCOUNT),
        UpdatedBy_user=N'SYSTEM',Updatedon_Date=GETDATE()
    FROM dbo.Lead_Promotion_master Master WITH(UPDLOCK,HOLDLOCK)
    JOIN @PromotionSeeds Seed ON Seed.PromotionKey=Master.PromotionName
    WHERE Seed.ApplyConfiguration=1;

    DECLARE @MaxSRNO INT;
    SELECT @MaxSRNO=ISNULL(MAX(SRNO),0)
    FROM dbo.Lead_Promotion_master WITH(UPDLOCK,HOLDLOCK);

    ;WITH Missing AS
    (
        SELECT Seed.*,
            ROW_NUMBER() OVER(ORDER BY Seed.PromotionKey) AS RowNumber
        FROM @PromotionSeeds Seed
        WHERE NOT EXISTS
        (
            SELECT 1
            FROM dbo.Lead_Promotion_master Master WITH(UPDLOCK,HOLDLOCK)
            WHERE Master.PromotionName=Seed.PromotionKey
        )
    )
    INSERT dbo.Lead_Promotion_master
        (SRNO,PromotionName,PromotionDisplayName,DiscountPerc,StartDate,EndDate,
         Createdby_user,Createdon_date,Status,UsePromotionFeeRates,
         FEE_APV,FEE_Buyout,FEE_Cashout,FEE_Equity,FEE_FV,FEE_MBRE,FEE_OPV,FEE_Topup,
         UsePromotionFeeLimits,MIN_FEE,MAX_FEE,
         SKIP_MASTER_DISCOUNT)
    SELECT @MaxSRNO+Missing.RowNumber,Missing.PromotionKey,Missing.PromotionDisplayName,
        COALESCE(Missing.DiscountPerc,0),NULL,NULL,N'SYSTEM',GETDATE(),N'A',
        COALESCE(Missing.UsePromotionFeeRates,0),
        Missing.FEE_APV,Missing.FEE_Buyout,Missing.FEE_Cashout,Missing.FEE_Equity,
        Missing.FEE_FV,Missing.FEE_MBRE,Missing.FEE_OPV,Missing.FEE_Topup,
        COALESCE(Missing.UsePromotionFeeLimits,0),Missing.MIN_FEE,Missing.MAX_FEE,
        COALESCE(Missing.SKIP_MASTER_DISCOUNT,1)
    FROM Missing;

    DELETE Master
    FROM dbo.Lead_Promotion_master Master
    WHERE NOT EXISTS
    (
        SELECT 1 FROM @PromotionSeeds Seed
        WHERE Seed.PromotionKey=Master.PromotionName
    );

    DECLARE @ValidationRuleId INT;
    SELECT @ValidationRuleId=RuleId
    FROM dbo.Lead_Promotion_Validation_Rule WITH(UPDLOCK,HOLDLOCK)
    WHERE RuleName=N'Aggregator Equity Release promotion selection';
    IF @ValidationRuleId IS NULL
    BEGIN
        INSERT dbo.Lead_Promotion_Validation_Rule(RuleName,ErrorMessage,IsEnabled)
        VALUES(N'Aggregator Equity Release promotion selection',
            N'The Aggregator Equity Release promotions require Source of Submission = Aggregator and Product = Equity Release.',1);
        SET @ValidationRuleId=SCOPE_IDENTITY();
    END
    ELSE
        UPDATE dbo.Lead_Promotion_Validation_Rule
        SET ErrorMessage=N'The Aggregator Equity Release promotions require Source of Submission = Aggregator and Product = Equity Release.',
            IsEnabled=1
        WHERE RuleId=@ValidationRuleId;

    DELETE dbo.Lead_Promotion_Validation_Condition WHERE RuleId=@ValidationRuleId;
    DELETE dbo.Lead_Promotion_Validation_Allowed WHERE RuleId=@ValidationRuleId;
    INSERT dbo.Lead_Promotion_Validation_Condition
        (RuleId,ConditionGroup,ConditionSequence,SourceSchema,SourceTable,LeadKeyColumn,SourceField,ExpectedValue)
    VALUES
        (@ValidationRuleId,1,1,N'dbo',N'lead_details',N'lead_no',N'Lead_Source_OF_Submission',N'Aggregator'),
        (@ValidationRuleId,1,2,N'dbo',N'LEAD_DETAILS_FINANCE',N'lead_no',N'Lead_Product',N'Equity Release');
    INSERT dbo.Lead_Promotion_Validation_Allowed(RuleId,PromotionName)
    VALUES
        (@ValidationRuleId,N'Aggregator-NSTL-Equity Release'),
        (@ValidationRuleId,N'Aggregator-Equity Release-Standard'),
        (@ValidationRuleId,N'Aggregator-STL-Equity Release');

    DECLARE @ResidencyRuleId INT;
    SELECT @ResidencyRuleId=RuleId
    FROM dbo.Lead_Promotion_Validation_Rule WITH(UPDLOCK,HOLDLOCK)
    WHERE RuleName=N'Promotion residency selection';
    IF @ResidencyRuleId IS NULL
    BEGIN
        INSERT dbo.Lead_Promotion_Validation_Rule(RuleName,ErrorMessage,IsEnabled)
        VALUES(N'Promotion residency selection',
            N'The selected promotion does not match the customer residency type.',1);
        SET @ResidencyRuleId=SCOPE_IDENTITY();
    END
    ELSE
        UPDATE dbo.Lead_Promotion_Validation_Rule
        SET ErrorMessage=N'The selected promotion does not match the customer residency type.',
            IsEnabled=1
        WHERE RuleId=@ResidencyRuleId;

    DELETE dbo.Lead_Promotion_Validation_Condition WHERE RuleId=@ResidencyRuleId;
    DELETE dbo.Lead_Promotion_Validation_Allowed WHERE RuleId=@ResidencyRuleId;
    INSERT dbo.Lead_Promotion_Validation_Condition
        (RuleId,ConditionGroup,ConditionSequence,SourceSchema,SourceTable,LeadKeyColumn,SourceField,ExpectedValue)
    VALUES
        (@ResidencyRuleId,1,1,N'dbo',N'LEAD_DETAILS_FINANCE',N'lead_no',N'lead_fin_promotiontype',
            N'GHP-NSTL-100% Processing Fee Discount (Resident)~GHP-NSTL-100% Processing Fee Discount (Non-Resident)~GHP-STL-100% Processing Fee Discount (Resident)~GHP-STL-100% Processing Fee Discount (Non-Resident)~NSTL-0.75% Processing Fee (Resident)~NSTL-0.75% Processing Fee (Non-Resident)~STL-100% Processing Fee Discount (Resident)~STL-100% Processing Fee Discount (Non-Resident)'),
        (@ResidencyRuleId,1,2,N'dbo',N'lead_details',N'lead_no',N'CUSTOMER_RES_TYPE',
            N'Resident~Resident - Company'),
        (@ResidencyRuleId,2,1,N'dbo',N'LEAD_DETAILS_FINANCE',N'lead_no',N'lead_fin_promotiontype',
            N'GHP-NSTL-100% Processing Fee Discount (Resident)~GHP-NSTL-100% Processing Fee Discount (Non-Resident)~GHP-STL-100% Processing Fee Discount (Resident)~GHP-STL-100% Processing Fee Discount (Non-Resident)~NSTL-0.75% Processing Fee (Resident)~NSTL-0.75% Processing Fee (Non-Resident)~STL-100% Processing Fee Discount (Resident)~STL-100% Processing Fee Discount (Non-Resident)'),
        (@ResidencyRuleId,2,2,N'dbo',N'lead_details',N'lead_no',N'CUSTOMER_RES_TYPE',
            N'Non-Resident~Non-Resident - Company');
    INSERT dbo.Lead_Promotion_Validation_Allowed(RuleId,PromotionName)
    VALUES
        (@ResidencyRuleId,N'GHP-NSTL-100% Processing Fee Discount (Resident)'),
        (@ResidencyRuleId,N'GHP-NSTL-100% Processing Fee Discount (Non-Resident)'),
        (@ResidencyRuleId,N'GHP-STL-100% Processing Fee Discount (Resident)'),
        (@ResidencyRuleId,N'GHP-STL-100% Processing Fee Discount (Non-Resident)'),
        (@ResidencyRuleId,N'NSTL-0.75% Processing Fee (Resident)'),
        (@ResidencyRuleId,N'NSTL-0.75% Processing Fee (Non-Resident)'),
        (@ResidencyRuleId,N'STL-100% Processing Fee Discount (Resident)'),
        (@ResidencyRuleId,N'STL-100% Processing Fee Discount (Non-Resident)');

    COMMIT TRANSACTION;
END TRY
BEGIN CATCH
    IF XACT_STATE()<>0 ROLLBACK TRANSACTION;
    DECLARE @SeedError NVARCHAR(4000),@SeedSeverity INT,@SeedState INT;
    SELECT @SeedError=ERROR_MESSAGE(),@SeedSeverity=ERROR_SEVERITY(),@SeedState=ERROR_STATE();
    RAISERROR(@SeedError,@SeedSeverity,@SeedState);
    RETURN;
END CATCH;

SELECT Master.SRNO,Master.PromotionName,Master.PromotionDisplayName,
    Master.DiscountPerc,Master.StartDate,Master.EndDate,Master.Status,
    Master.UsePromotionFeeRates,Master.FEE_APV,Master.FEE_Buyout,Master.FEE_Cashout,
    Master.FEE_Equity,Master.FEE_FV,Master.FEE_MBRE,Master.FEE_OPV,Master.FEE_Topup,
    Master.UsePromotionFeeLimits,Master.MIN_FEE,Master.MAX_FEE,
    Master.SKIP_MASTER_DISCOUNT
FROM dbo.Lead_Promotion_master Master
WHERE EXISTS
(
    SELECT 1 FROM @PromotionSeeds Seed
    WHERE Seed.PromotionKey=Master.PromotionName
)
ORDER BY Master.PromotionName,Master.SRNO;
GO
