SET NOCOUNT ON;
SET XACT_ABORT ON;

DECLARE @RoleName nvarchar(150) = N'Administrator';
DECLARE @ActorUserId char(32) = 'admin'; -- Resolved by USERID; change if needed.
DECLARE @RoleId int;
DECLARE @ActorId int;

IF (SELECT COUNT(*) FROM dbo.ROLES WHERE ROLENAME = @RoleName AND ISACTIVE = 1) <> 1
    THROW 50010, 'Expected exactly one active Administrator role.', 1;
SELECT @RoleId = ROLEID FROM dbo.ROLES WHERE ROLENAME = @RoleName AND ISACTIVE = 1;

IF (SELECT COUNT(*) FROM dbo.USERS WHERE USERID = @ActorUserId AND ACTIVE = 1) <> 1
    THROW 50011, 'Expected exactly one active actor user with USERID=admin.', 1;
SELECT @ActorId = ID FROM dbo.USERS WHERE USERID = @ActorUserId AND ACTIVE = 1;

IF EXISTS (SELECT 1 FROM dbo.USERS WHERE USERID IN (
    'dib87360fb9',
    'dib7dc48758',
    'dib7de6357e',
    'dib5b81841e',
    'dib9c89b7da',
    'dibf8d54fe2',
    'dib9aee9b92',
    'diba43fab4a',
    'dibe93d2f00',
    'dibbacbc203'
))
    THROW 50012, 'At least one generated USERID already exists; no accounts were added.', 1;

BEGIN TRY
    BEGIN TRANSACTION;

    EXEC dbo.sp_DCS_User_Insert
        @userId = 'dib87360fb9',
        @userName = N'Abedin',
        @password = 'PBKDF2-SHA256$600000$Q6Umq+d8kW5D8i6ZXIW0kA==$ofcxqywAgte9RL9YX9cuLcm3QkdGJc3mZhBCHrcH0rM=',
        @address = NULL,
        @telephoneNo = NULL,
        @mobileno = NULL,
        @faxNo = NULL,
        @emailId = NULL,
        @roleId = @RoleId,
        @active = 1,
        @isLDAP = 0,
        @uId = @ActorId;

    EXEC dbo.sp_DCS_User_Insert
        @userId = 'dib7dc48758',
        @userName = N'Administrator',
        @password = 'PBKDF2-SHA256$600000$oKGq4b+wfq1A1CIQJzy6jQ==$lffkcidl52zDXrQbC41zMlJRZE/Wtr4FdL+NOPbcS5Q=',
        @address = NULL,
        @telephoneNo = NULL,
        @mobileno = NULL,
        @faxNo = NULL,
        @emailId = NULL,
        @roleId = @RoleId,
        @active = 1,
        @isLDAP = 0,
        @uId = @ActorId;

    EXEC dbo.sp_DCS_User_Insert
        @userId = 'dib7de6357e',
        @userName = N'Adnan Hassan',
        @password = 'PBKDF2-SHA256$600000$VutHPTsqQfd31gjp/CIJvA==$RBX3l9xyLGBl/rpZnIrx9Vx+VUJHAzFqX4o5qP7ERCM=',
        @address = NULL,
        @telephoneNo = NULL,
        @mobileno = NULL,
        @faxNo = NULL,
        @emailId = NULL,
        @roleId = @RoleId,
        @active = 1,
        @isLDAP = 0,
        @uId = @ActorId;

    EXEC dbo.sp_DCS_User_Insert
        @userId = 'dib5b81841e',
        @userName = N'Ibrahim Gadiwala',
        @password = 'PBKDF2-SHA256$600000$Qw4Xcln6Bl6Lj7EglDlnFA==$Ck9hEzm7tmKPY0gF5yBvJETziYqpp4IyCkTzAR6mlJI=',
        @address = NULL,
        @telephoneNo = NULL,
        @mobileno = NULL,
        @faxNo = NULL,
        @emailId = NULL,
        @roleId = @RoleId,
        @active = 1,
        @isLDAP = 0,
        @uId = @ActorId;

    EXEC dbo.sp_DCS_User_Insert
        @userId = 'dib9c89b7da',
        @userName = N'Khaled',
        @password = 'PBKDF2-SHA256$600000$9qXwU8udXzI2u7DCCP3EqA==$cfiF3+0jdAIcjyG1DO5nnXKLIdJ/IkXJPyI3c5iySgg=',
        @address = NULL,
        @telephoneNo = NULL,
        @mobileno = NULL,
        @faxNo = NULL,
        @emailId = NULL,
        @roleId = @RoleId,
        @active = 1,
        @isLDAP = 0,
        @uId = @ActorId;

    EXEC dbo.sp_DCS_User_Insert
        @userId = 'dibf8d54fe2',
        @userName = N'Rajan Selliah',
        @password = 'PBKDF2-SHA256$600000$rupReRa2Nlm+rBmxcwgxqA==$i7fXUbRk2pzetYqn5fl+lQki6/FOhWODrRDggtrwT7s=',
        @address = NULL,
        @telephoneNo = NULL,
        @mobileno = NULL,
        @faxNo = NULL,
        @emailId = NULL,
        @roleId = @RoleId,
        @active = 1,
        @isLDAP = 0,
        @uId = @ActorId;

    EXEC dbo.sp_DCS_User_Insert
        @userId = 'dib9aee9b92',
        @userName = N'Shabbir Husen',
        @password = 'PBKDF2-SHA256$600000$4W8CMAXuSlzLgg2paqg5Aw==$/QoLCSibG8FzCW7EACbp7dLfAKSTq8mFXSVivKK03Xo=',
        @address = NULL,
        @telephoneNo = NULL,
        @mobileno = NULL,
        @faxNo = NULL,
        @emailId = NULL,
        @roleId = @RoleId,
        @active = 1,
        @isLDAP = 0,
        @uId = @ActorId;

    EXEC dbo.sp_DCS_User_Insert
        @userId = 'diba43fab4a',
        @userName = N'srinivas',
        @password = 'PBKDF2-SHA256$600000$/5cdpapcJIPJEVeDwRGDxw==$wr79XiYBuNpcZ+5H2aUraB2Laqe+N7ISKsFntdfY3II=',
        @address = NULL,
        @telephoneNo = NULL,
        @mobileno = NULL,
        @faxNo = NULL,
        @emailId = NULL,
        @roleId = @RoleId,
        @active = 1,
        @isLDAP = 0,
        @uId = @ActorId;

    EXEC dbo.sp_DCS_User_Insert
        @userId = 'dibe93d2f00',
        @userName = N'udeepa',
        @password = 'PBKDF2-SHA256$600000$/pWv0DbQ+ycgapGKTLH2+w==$zMG+jYKi9g/VPruiNVAbc+wcf/N9WxxCVRL5qhFqqkY=',
        @address = NULL,
        @telephoneNo = NULL,
        @mobileno = NULL,
        @faxNo = NULL,
        @emailId = NULL,
        @roleId = @RoleId,
        @active = 1,
        @isLDAP = 0,
        @uId = @ActorId;

    EXEC dbo.sp_DCS_User_Insert
        @userId = 'dibbacbc203',
        @userName = N'Zeeshan Sharfuddin Rajiwate',
        @password = 'PBKDF2-SHA256$600000$3rEM0DpdWNENGpNqAJCxLA==$CvJ3ihrEE78v5kwPEBDg7cjPioMDTYTKCqLCYunPCQM=',
        @address = NULL,
        @telephoneNo = NULL,
        @mobileno = NULL,
        @faxNo = NULL,
        @emailId = NULL,
        @roleId = @RoleId,
        @active = 1,
        @isLDAP = 0,
        @uId = @ActorId;

    COMMIT TRANSACTION;
END TRY
BEGIN CATCH
    IF XACT_STATE() <> 0 ROLLBACK TRANSACTION;
    THROW;
END CATCH;
