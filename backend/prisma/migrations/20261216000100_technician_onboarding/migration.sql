-- CreateEnum
CREATE TYPE "OnboardingStatus" AS ENUM ('PENDING_ACTIVATION', 'ACTIVE', 'RESET_REQUIRED');

-- CreateEnum
CREATE TYPE "ChallengePurpose" AS ENUM ('ACTIVATION', 'PIN_RESET', 'NEW_DEVICE');

-- AlterTable
ALTER TABLE "users" ADD COLUMN     "employee_id" VARCHAR(40),
ADD COLUMN     "failed_login_attempts" INTEGER NOT NULL DEFAULT 0,
ADD COLUMN     "is_active" BOOLEAN NOT NULL DEFAULT true,
ADD COLUMN     "locked_until" TIMESTAMPTZ(3),
ADD COLUMN     "onboarding_status" "OnboardingStatus" NOT NULL DEFAULT 'PENDING_ACTIVATION',
ADD COLUMN     "phone_number" VARCHAR(16),
ALTER COLUMN "email" DROP NOT NULL,
ALTER COLUMN "password_hash" DROP NOT NULL;

-- CreateTable
CREATE TABLE "registered_devices" (
    "id" UUID NOT NULL DEFAULT gen_random_uuid(),
    "user_id" UUID NOT NULL,
    "device_identifier" UUID NOT NULL,
    "device_name" VARCHAR(120) NOT NULL,
    "platform" VARCHAR(32) NOT NULL,
    "device_credential_hash" VARCHAR(64) NOT NULL,
    "pin_hash" VARCHAR(255) NOT NULL,
    "failed_pin_attempts" INTEGER NOT NULL DEFAULT 0,
    "locked_until" TIMESTAMPTZ(3),
    "is_active" BOOLEAN NOT NULL DEFAULT true,
    "registered_at" TIMESTAMPTZ(3) NOT NULL DEFAULT CURRENT_TIMESTAMP,
    "last_used_at" TIMESTAMPTZ(3),
    "revoked_at" TIMESTAMPTZ(3),

    CONSTRAINT "registered_devices_pkey" PRIMARY KEY ("id")
);

-- CreateTable
CREATE TABLE "activation_challenges" (
    "id" UUID NOT NULL DEFAULT gen_random_uuid(),
    "user_id" UUID NOT NULL,
    "code_hash" VARCHAR(64) NOT NULL,
    "purpose" "ChallengePurpose" NOT NULL,
    "expires_at" TIMESTAMPTZ(3) NOT NULL,
    "consumed_at" TIMESTAMPTZ(3),
    "revoked_at" TIMESTAMPTZ(3),
    "verified_at" TIMESTAMPTZ(3),
    "grant_hash" VARCHAR(64),
    "grant_expires_at" TIMESTAMPTZ(3),
    "failed_attempts" INTEGER NOT NULL DEFAULT 0,
    "created_by_id" UUID NOT NULL,
    "created_at" TIMESTAMPTZ(3) NOT NULL DEFAULT CURRENT_TIMESTAMP,

    CONSTRAINT "activation_challenges_pkey" PRIMARY KEY ("id")
);

-- CreateTable
CREATE TABLE "sessions" (
    "id" UUID NOT NULL DEFAULT gen_random_uuid(),
    "user_id" UUID NOT NULL,
    "device_id" UUID,
    "created_at" TIMESTAMPTZ(3) NOT NULL DEFAULT CURRENT_TIMESTAMP,
    "expires_at" TIMESTAMPTZ(3) NOT NULL,
    "revoked_at" TIMESTAMPTZ(3),
    "reauthenticated_at" TIMESTAMPTZ(3),

    CONSTRAINT "sessions_pkey" PRIMARY KEY ("id")
);

-- CreateTable
CREATE TABLE "security_audits" (
    "id" UUID NOT NULL DEFAULT gen_random_uuid(),
    "actor_id" UUID NOT NULL,
    "target_id" UUID NOT NULL,
    "action" VARCHAR(64) NOT NULL,
    "created_at" TIMESTAMPTZ(3) NOT NULL DEFAULT CURRENT_TIMESTAMP,

    CONSTRAINT "security_audits_pkey" PRIMARY KEY ("id")
);

-- CreateIndex
CREATE INDEX "registered_devices_user_id_is_active_idx" ON "registered_devices"("user_id", "is_active");

-- CreateIndex
CREATE INDEX "activation_challenges_user_id_created_at_idx" ON "activation_challenges"("user_id", "created_at");

-- CreateIndex
CREATE INDEX "activation_challenges_expires_at_idx" ON "activation_challenges"("expires_at");

-- CreateIndex
CREATE INDEX "sessions_user_id_revoked_at_idx" ON "sessions"("user_id", "revoked_at");

-- CreateIndex
CREATE INDEX "sessions_device_id_idx" ON "sessions"("device_id");

-- CreateIndex
CREATE INDEX "security_audits_target_id_created_at_idx" ON "security_audits"("target_id", "created_at");

-- CreateIndex
CREATE UNIQUE INDEX "users_phone_number_key" ON "users"("phone_number");

-- CreateIndex
CREATE UNIQUE INDEX "users_employee_id_key" ON "users"("employee_id");

-- CreateIndex
CREATE INDEX "users_role_is_active_onboarding_status_idx" ON "users"("role", "is_active", "onboarding_status");

-- AddForeignKey
ALTER TABLE "registered_devices" ADD CONSTRAINT "registered_devices_user_id_fkey" FOREIGN KEY ("user_id") REFERENCES "users"("id") ON DELETE RESTRICT ON UPDATE CASCADE;

-- AddForeignKey
ALTER TABLE "activation_challenges" ADD CONSTRAINT "activation_challenges_user_id_fkey" FOREIGN KEY ("user_id") REFERENCES "users"("id") ON DELETE RESTRICT ON UPDATE CASCADE;

-- AddForeignKey
ALTER TABLE "activation_challenges" ADD CONSTRAINT "activation_challenges_created_by_id_fkey" FOREIGN KEY ("created_by_id") REFERENCES "users"("id") ON DELETE RESTRICT ON UPDATE CASCADE;

-- AddForeignKey
ALTER TABLE "sessions" ADD CONSTRAINT "sessions_user_id_fkey" FOREIGN KEY ("user_id") REFERENCES "users"("id") ON DELETE RESTRICT ON UPDATE CASCADE;

-- AddForeignKey
ALTER TABLE "sessions" ADD CONSTRAINT "sessions_device_id_fkey" FOREIGN KEY ("device_id") REFERENCES "registered_devices"("id") ON DELETE RESTRICT ON UPDATE CASCADE;

-- AddForeignKey
ALTER TABLE "security_audits" ADD CONSTRAINT "security_audits_actor_id_fkey" FOREIGN KEY ("actor_id") REFERENCES "users"("id") ON DELETE RESTRICT ON UPDATE CASCADE;

-- AddForeignKey
ALTER TABLE "security_audits" ADD CONSTRAINT "security_audits_target_id_fkey" FOREIGN KEY ("target_id") REFERENCES "users"("id") ON DELETE RESTRICT ON UPDATE CASCADE;

-- Preserve all legacy identities and hashes. No invented phone numbers.
UPDATE users SET onboarding_status = 'ACTIVE' WHERE role = 'ADMIN';
ALTER TABLE users ADD CONSTRAINT admin_credentials_required CHECK
  (role <> 'ADMIN' OR (email IS NOT NULL AND password_hash IS NOT NULL));
ALTER TABLE users ADD CONSTRAINT user_attempts_nonnegative CHECK (failed_login_attempts >= 0);
CREATE UNIQUE INDEX one_active_device_per_user ON registered_devices(user_id) WHERE is_active;
ALTER TABLE registered_devices ADD CONSTRAINT device_revocation_consistent CHECK
  ((is_active AND revoked_at IS NULL) OR (NOT is_active AND revoked_at IS NOT NULL));
ALTER TABLE registered_devices ADD CONSTRAINT device_attempts_nonnegative CHECK (failed_pin_attempts >= 0);
ALTER TABLE activation_challenges ADD CONSTRAINT challenge_attempts_nonnegative CHECK (failed_attempts >= 0);
