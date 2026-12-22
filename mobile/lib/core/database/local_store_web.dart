import 'local_record.dart';

InspectionStore createInspectionStore(String ownerId) =>
    MemoryInspectionStore(ownerId);
