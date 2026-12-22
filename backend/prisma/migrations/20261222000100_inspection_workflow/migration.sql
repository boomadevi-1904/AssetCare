-- CreateEnum
CREATE TYPE "MaintenancePriority" AS ENUM ('LOW', 'MEDIUM', 'HIGH');

-- CreateEnum
CREATE TYPE "MaintenanceStatus" AS ENUM ('OPEN', 'IN_PROGRESS', 'COMPLETED', 'CANCELLED');

-- AlterTable
ALTER TABLE "inspections" ADD COLUMN     "inspected_at" TIMESTAMPTZ(3) NOT NULL DEFAULT CURRENT_TIMESTAMP,
ADD COLUMN     "location_accuracy" DOUBLE PRECISION,
ADD COLUMN     "location_captured_at" TIMESTAMPTZ(3),
ADD COLUMN     "request_fingerprint" VARCHAR(64),
ADD COLUMN     "submitted_at" TIMESTAMPTZ(3) NOT NULL DEFAULT CURRENT_TIMESTAMP;

-- AlterTable
ALTER TABLE "attachments" ADD COLUMN     "checksum" VARCHAR(64);

-- AlterTable
ALTER TABLE "notifications" ADD COLUMN     "event_key" VARCHAR(255),
ADD COLUMN     "maintenance_id" UUID,
ADD COLUMN     "read_at" TIMESTAMPTZ(3),
ADD COLUMN     "type" VARCHAR(64) NOT NULL DEFAULT 'GENERAL';

-- AlterTable
ALTER TABLE "device_tokens" ADD COLUMN     "device_id" UUID,
ADD COLUMN     "is_active" BOOLEAN NOT NULL DEFAULT true;

-- CreateTable
CREATE TABLE "maintenance_requests" (
    "id" UUID NOT NULL DEFAULT gen_random_uuid(),
    "asset_id" UUID NOT NULL,
    "inspection_id" UUID,
    "assigned_technician_id" UUID NOT NULL,
    "created_by_id" UUID NOT NULL,
    "title" VARCHAR(160) NOT NULL,
    "description" TEXT NOT NULL,
    "priority" "MaintenancePriority" NOT NULL DEFAULT 'MEDIUM',
    "status" "MaintenanceStatus" NOT NULL DEFAULT 'OPEN',
    "due_date" TIMESTAMPTZ(3),
    "resolution_remarks" TEXT,
    "cancellation_reason" TEXT,
    "completed_at" TIMESTAMPTZ(3),
    "created_at" TIMESTAMPTZ(3) NOT NULL DEFAULT CURRENT_TIMESTAMP,
    "updated_at" TIMESTAMPTZ(3) NOT NULL,

    CONSTRAINT "maintenance_requests_pkey" PRIMARY KEY ("id")
);

-- CreateTable
CREATE TABLE "object_cleanup" (
    "object_key" VARCHAR(512) NOT NULL,
    "eligible_at" TIMESTAMPTZ(3) NOT NULL,
    "created_at" TIMESTAMPTZ(3) NOT NULL DEFAULT CURRENT_TIMESTAMP,

    CONSTRAINT "object_cleanup_pkey" PRIMARY KEY ("object_key")
);

-- CreateTable
CREATE TABLE "notification_outbox" (
    "id" UUID NOT NULL DEFAULT gen_random_uuid(),
    "notification_id" UUID NOT NULL,
    "attempts" INTEGER NOT NULL DEFAULT 0,
    "available_at" TIMESTAMPTZ(3) NOT NULL DEFAULT CURRENT_TIMESTAMP,
    "delivered_at" TIMESTAMPTZ(3),
    "lease_until" TIMESTAMPTZ(3),

    CONSTRAINT "notification_outbox_pkey" PRIMARY KEY ("id")
);

-- CreateIndex
CREATE UNIQUE INDEX "maintenance_requests_inspection_id_key" ON "maintenance_requests"("inspection_id");

-- CreateIndex
CREATE INDEX "maintenance_requests_assigned_technician_id_status_created__idx" ON "maintenance_requests"("assigned_technician_id", "status", "created_at");

-- CreateIndex
CREATE INDEX "maintenance_requests_asset_id_created_at_idx" ON "maintenance_requests"("asset_id", "created_at");

-- CreateIndex
CREATE INDEX "maintenance_requests_status_created_at_idx" ON "maintenance_requests"("status", "created_at");

-- CreateIndex
CREATE INDEX "object_cleanup_eligible_at_idx" ON "object_cleanup"("eligible_at");

-- CreateIndex
CREATE UNIQUE INDEX "notification_outbox_notification_id_key" ON "notification_outbox"("notification_id");

-- CreateIndex
CREATE INDEX "notification_outbox_delivered_at_available_at_idx" ON "notification_outbox"("delivered_at", "available_at");

-- CreateIndex
CREATE UNIQUE INDEX "notifications_event_key_key" ON "notifications"("event_key");

-- AddForeignKey
ALTER TABLE "notifications" ADD CONSTRAINT "notifications_maintenance_id_fkey" FOREIGN KEY ("maintenance_id") REFERENCES "maintenance_requests"("id") ON DELETE SET NULL ON UPDATE CASCADE;

-- AddForeignKey
ALTER TABLE "device_tokens" ADD CONSTRAINT "device_tokens_device_id_fkey" FOREIGN KEY ("device_id") REFERENCES "registered_devices"("id") ON DELETE CASCADE ON UPDATE CASCADE;

-- AddForeignKey
ALTER TABLE "maintenance_requests" ADD CONSTRAINT "maintenance_requests_asset_id_fkey" FOREIGN KEY ("asset_id") REFERENCES "assets"("id") ON DELETE RESTRICT ON UPDATE CASCADE;

-- AddForeignKey
ALTER TABLE "maintenance_requests" ADD CONSTRAINT "maintenance_requests_inspection_id_fkey" FOREIGN KEY ("inspection_id") REFERENCES "inspections"("id") ON DELETE RESTRICT ON UPDATE CASCADE;

-- AddForeignKey
ALTER TABLE "maintenance_requests" ADD CONSTRAINT "maintenance_requests_assigned_technician_id_fkey" FOREIGN KEY ("assigned_technician_id") REFERENCES "users"("id") ON DELETE RESTRICT ON UPDATE CASCADE;

-- AddForeignKey
ALTER TABLE "maintenance_requests" ADD CONSTRAINT "maintenance_requests_created_by_id_fkey" FOREIGN KEY ("created_by_id") REFERENCES "users"("id") ON DELETE RESTRICT ON UPDATE CASCADE;

-- AddForeignKey
ALTER TABLE "notification_outbox" ADD CONSTRAINT "notification_outbox_notification_id_fkey" FOREIGN KEY ("notification_id") REFERENCES "notifications"("id") ON DELETE CASCADE ON UPDATE CASCADE;

-- Preserve legacy chronology instead of assigning migration time as inspection time.
UPDATE inspections SET inspected_at = created_at, submitted_at = created_at;
UPDATE notifications SET read_at = created_at WHERE is_read = true;
ALTER TABLE inspections ADD CONSTRAINT inspections_accuracy_check CHECK (location_accuracy IS NULL OR (location_accuracy >= 0 AND location_accuracy <= 100000));
ALTER TABLE maintenance_requests ADD CONSTRAINT maintenance_completion_check CHECK ((status = 'COMPLETED') = (completed_at IS NOT NULL));
ALTER TABLE maintenance_requests ADD CONSTRAINT maintenance_resolution_check CHECK (status <> 'COMPLETED' OR (resolution_remarks IS NOT NULL AND length(trim(resolution_remarks)) >= 10));
ALTER TABLE maintenance_requests ADD CONSTRAINT maintenance_cancellation_check CHECK (status <> 'CANCELLED' OR (cancellation_reason IS NOT NULL AND length(trim(cancellation_reason)) >= 10));
