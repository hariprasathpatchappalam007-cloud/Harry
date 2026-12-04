/*
Read-only diagnostic for an unexpectedly low Aggregator Equity Release fee.
Change @LeadNo if the affected lead is not LD-00072055. Share both result sets.
*/
SET NOCOUNT ON;

DECLARE @LeadNo NVARCHAR(100)=N'LD-00072055';

SELECT DB_NAME() AS CurrentDatabase,@LeadNo AS LeadNo;

;WITH LeadContext AS
(
    SELECT
        Finance.lead_no AS LeadNo,
        Finance.lead_product AS ProductType,
        Finance.LEAD_FIN_REFINANCETYPE AS ProductSubType,
        Finance.lead_fin_promotiontype AS SelectedPromotion,
        REPLACE(REPLACE(REPLACE(REPLACE(
            LTRIM(RTRIM(ISNULL(Finance.lead_fin_promotiontype,N''))),
            NCHAR(8209),N'-'),NCHAR(8211),N'-'),NCHAR(8212),N'-'),N' - ',N'-')
            AS NormalizedPromotion,
        ISNULL(Finance.finance_amount,0) AS FinanceAmount,
        ISNULL(Finance.lead_prop_org_value,0) AS OriginalPropertyValue,
        ISNULL(Finance.lead_prop_appr_value,0) AS AppraisedPropertyValue,
        ISNULL(Finance.lead_fin_buyout_repay_amt,0) AS BuyoutAmount,
        ISNULL(Finance.lead_fin_topup_amt,0) AS TopupAmount,
        ISNULL(Finance.lead_fin_Equity_amt,0) AS EquityAmount,
        ISNULL(Finance.lead_fin_cashout_amt,0) AS CashoutAmount,
        ISNULL(Finance.MBRE_AMOUNT,0) AS MBREAmount,
        Lead.CUSTOMER_RES_TYPE AS ResidencyType,
        Lead.Lead_Source_OF_Submission AS SourceOfSubmission,
        OtherDetails.staffyn AS StaffValue,
        CASE
            WHEN UPPER(LTRIM(RTRIM(ISNULL(OtherDetails.staffyn,N'')))) IN (N'YES',N'Y',N'1')
                THEN N'Yes'
            ELSE N'No'
        END AS NormalizedStaff,
        PropertyDetails.property_projectid AS ProjectID
    FROM dbo.LEAD_DETAILS_FINANCE Finance
    LEFT JOIN dbo.lead_details Lead ON Lead.lead_no=Finance.lead_no
    LEFT JOIN dbo.lead_details_others OtherDetails ON OtherDetails.lead_no=Finance.lead_no
    LEFT JOIN dbo.LEAD_DETAILS_PROPERTY PropertyDetails ON PropertyDetails.lead_no=Finance.lead_no
    WHERE Finance.lead_no=@LeadNo
)
SELECT
    Context.LeadNo,Context.ProductType,Context.ProductSubType,
    Context.SelectedPromotion,Context.ResidencyType,Context.SourceOfSubmission,
    Context.StaffValue,Context.NormalizedStaff,Context.ProjectID,
    Context.FinanceAmount,Context.OriginalPropertyValue,Context.AppraisedPropertyValue,
    Context.BuyoutAmount,Context.TopupAmount,Context.EquityAmount,
    Context.CashoutAmount,Context.MBREAmount,
    Promotion.PromotionName AS MatchedPromotionKey,
    Promotion.PromotionDisplayName AS PromotionDisplayName,
    Promotion.Status AS PromotionStatus,
    Promotion.UsePromotionFeeRates,
    Promotion.FEE_FV AS PromotionFVRate,
    Promotion.FEE_OPV AS PromotionOPVRate,
    Promotion.FEE_APV AS PromotionAPVRate,
    Promotion.FEE_Buyout AS PromotionBuyoutRate,
    Promotion.FEE_Topup AS PromotionTopupRate,
    Promotion.FEE_Equity AS PromotionEquityRate,
    Promotion.FEE_Cashout AS PromotionCashoutRate,
    Promotion.FEE_MBRE AS PromotionMBRERate,
    Promotion.UsePromotionFeeLimits,
    Promotion.MIN_FEE AS PromotionMinFee,
    Promotion.MAX_FEE AS PromotionMaxFee,
    FeeMaster.FEE_Equity AS FeeMasterEquityRate,
    FeeMaster.MIN_FEE AS FeeMasterMinFee,
    FeeMaster.MAX_FEE AS FeeMasterMaxFee,
    EffectiveRates.FVRateUsed,
    EffectiveRates.OPVRateUsed,
    EffectiveRates.APVRateUsed,
    EffectiveRates.BuyoutRateUsed,
    EffectiveRates.TopupRateUsed,
    EffectiveRates.EquityRateUsed,
    EffectiveRates.CashoutRateUsed,
    EffectiveRates.MBRERateUsed,
    CONVERT(DECIMAL(20,2),Context.EquityAmount*ISNULL(EffectiveRates.EquityRateUsed,0)/100.0)
        AS EquityFeeBeforeCaps,
    EffectiveLimits.MinFeeUsed,
    EffectiveLimits.MaxFeeUsed,
    CONVERT(DECIMAL(20,2),RawFee.CalculatedFeeBeforeCaps) AS CalculatedFeeBeforeCaps,
    CONVERT(DECIMAL(20,2),
        CASE
            WHEN EffectiveLimits.MinFeeUsed IS NOT NULL
                 AND RawFee.CalculatedFeeBeforeCaps<EffectiveLimits.MinFeeUsed
                THEN EffectiveLimits.MinFeeUsed
            WHEN EffectiveLimits.MaxFeeUsed IS NOT NULL
                 AND RawFee.CalculatedFeeBeforeCaps>EffectiveLimits.MaxFeeUsed
                THEN EffectiveLimits.MaxFeeUsed
            ELSE RawFee.CalculatedFeeBeforeCaps
        END) AS CalculatedFeeAfterCaps
FROM LeadContext Context
OUTER APPLY
(
    SELECT TOP (1)
        Master.PromotionName,Master.PromotionDisplayName,Master.Status,
        Master.UsePromotionFeeRates,
        Master.FEE_FV,Master.FEE_OPV,Master.FEE_APV,Master.FEE_Buyout,
        Master.FEE_Topup,Master.FEE_Equity,Master.FEE_Cashout,Master.FEE_MBRE,
        Master.UsePromotionFeeLimits,Master.MIN_FEE,Master.MAX_FEE
    FROM dbo.Lead_Promotion_master Master
    WHERE REPLACE(REPLACE(REPLACE(REPLACE(
            LTRIM(RTRIM(ISNULL(Master.PromotionName,N''))),
            NCHAR(8209),N'-'),NCHAR(8211),N'-'),NCHAR(8212),N'-'),N' - ',N'-')
            =Context.NormalizedPromotion
       OR REPLACE(REPLACE(REPLACE(REPLACE(
            LTRIM(RTRIM(ISNULL(Master.PromotionDisplayName,N''))),
            NCHAR(8209),N'-'),NCHAR(8211),N'-'),NCHAR(8212),N'-'),N' - ',N'-')
            =Context.NormalizedPromotion
    ORDER BY CASE WHEN Master.PromotionName=Context.SelectedPromotion THEN 0 ELSE 1 END
) Promotion
OUTER APPLY
(
    SELECT TOP (1)
        Master.FEE_FV,Master.FEE_OPV,Master.FEE_APV,Master.FEE_Buyout,
        Master.FEE_Topup,Master.FEE_Equity,Master.FEE_Cashout,Master.FEE_MBRE,
        Master.MIN_FEE,Master.MAX_FEE
    FROM dbo.LEAD_ARR_FEE_MASTER Master
    WHERE Master.PRODUCT_TYPE=Context.ProductType
      AND Master.Product_SubTYPE=Context.ProductSubType
      AND Master.Residency_Type=Context.ResidencyType
      AND Master.Staff=Context.NormalizedStaff
      AND ISNULL(Master.Status,'A')='A'
    ORDER BY Master.Updatedon_Date DESC,Master.Createdon_Date DESC
) FeeMaster
CROSS APPLY
(
    SELECT
        CASE WHEN UPPER(LTRIM(RTRIM(ISNULL(Promotion.Status,N''))))=N'A'
                  AND ISNULL(Promotion.UsePromotionFeeRates,0)=1
            THEN COALESCE(Promotion.FEE_FV,FeeMaster.FEE_FV)
            ELSE FeeMaster.FEE_FV
        END AS FVRateUsed,
        CASE WHEN UPPER(LTRIM(RTRIM(ISNULL(Promotion.Status,N''))))=N'A'
                  AND ISNULL(Promotion.UsePromotionFeeRates,0)=1
            THEN COALESCE(Promotion.FEE_OPV,FeeMaster.FEE_OPV)
            ELSE FeeMaster.FEE_OPV
        END AS OPVRateUsed,
        CASE WHEN UPPER(LTRIM(RTRIM(ISNULL(Promotion.Status,N''))))=N'A'
                  AND ISNULL(Promotion.UsePromotionFeeRates,0)=1
            THEN COALESCE(Promotion.FEE_APV,FeeMaster.FEE_APV)
            ELSE FeeMaster.FEE_APV
        END AS APVRateUsed,
        CASE WHEN UPPER(LTRIM(RTRIM(ISNULL(Promotion.Status,N''))))=N'A'
                  AND ISNULL(Promotion.UsePromotionFeeRates,0)=1
            THEN COALESCE(Promotion.FEE_Buyout,FeeMaster.FEE_Buyout)
            ELSE FeeMaster.FEE_Buyout
        END AS BuyoutRateUsed,
        CASE WHEN UPPER(LTRIM(RTRIM(ISNULL(Promotion.Status,N''))))=N'A'
                  AND ISNULL(Promotion.UsePromotionFeeRates,0)=1
            THEN COALESCE(Promotion.FEE_Topup,FeeMaster.FEE_Topup)
            ELSE FeeMaster.FEE_Topup
        END AS TopupRateUsed,
        CASE WHEN UPPER(LTRIM(RTRIM(ISNULL(Promotion.Status,N''))))=N'A'
                  AND ISNULL(Promotion.UsePromotionFeeRates,0)=1
            THEN COALESCE(Promotion.FEE_Equity,FeeMaster.FEE_Equity)
            ELSE FeeMaster.FEE_Equity
        END AS EquityRateUsed,
        CASE WHEN UPPER(LTRIM(RTRIM(ISNULL(Promotion.Status,N''))))=N'A'
                  AND ISNULL(Promotion.UsePromotionFeeRates,0)=1
            THEN COALESCE(Promotion.FEE_Cashout,FeeMaster.FEE_Cashout)
            ELSE FeeMaster.FEE_Cashout
        END AS CashoutRateUsed,
        CASE WHEN UPPER(LTRIM(RTRIM(ISNULL(Promotion.Status,N''))))=N'A'
                  AND ISNULL(Promotion.UsePromotionFeeRates,0)=1
            THEN COALESCE(Promotion.FEE_MBRE,FeeMaster.FEE_MBRE)
            ELSE FeeMaster.FEE_MBRE
        END AS MBRERateUsed
) EffectiveRates
CROSS APPLY
(
    SELECT
        CASE WHEN UPPER(LTRIM(RTRIM(ISNULL(Promotion.Status,N''))))=N'A'
                  AND ISNULL(Promotion.UsePromotionFeeLimits,0)=1
            THEN Promotion.MIN_FEE
            ELSE FeeMaster.MIN_FEE
        END AS MinFeeUsed,
        CASE WHEN UPPER(LTRIM(RTRIM(ISNULL(Promotion.Status,N''))))=N'A'
                  AND ISNULL(Promotion.UsePromotionFeeLimits,0)=1
            THEN Promotion.MAX_FEE
            ELSE FeeMaster.MAX_FEE
        END AS MaxFeeUsed
) EffectiveLimits
CROSS APPLY
(
    SELECT
        Context.FinanceAmount*ISNULL(EffectiveRates.FVRateUsed,0)/100.0
        +Context.OriginalPropertyValue*ISNULL(EffectiveRates.OPVRateUsed,0)/100.0
        +Context.AppraisedPropertyValue*ISNULL(EffectiveRates.APVRateUsed,0)/100.0
        +Context.BuyoutAmount*ISNULL(EffectiveRates.BuyoutRateUsed,0)/100.0
        +Context.TopupAmount*ISNULL(EffectiveRates.TopupRateUsed,0)/100.0
        +Context.EquityAmount*ISNULL(EffectiveRates.EquityRateUsed,0)/100.0
        +Context.CashoutAmount*ISNULL(EffectiveRates.CashoutRateUsed,0)/100.0
        +Context.MBREAmount*ISNULL(EffectiveRates.MBRERateUsed,0)/100.0
            AS CalculatedFeeBeforeCaps
) RawFee;

EXEC dbo.PROC_Lead_Arrangement_FEE @REFNO=@LeadNo;
GO
