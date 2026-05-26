import 'business_model.dart';

// Flattened model combining Service + Business data for search results
class ServiceSearchItem {
  // Service fields
  final int serviceId;
  final String serviceName;
  final double servicePrice;
  final String? serviceImage;
  final String? serviceProfileImage;
  final String? serviceDescription;
  final int? serviceDuration;

  // Business fields
  final int businessId;
  final String businessName;
  final String? businessProfileImage;
  final String? businessBannerImage;

  // Type flag for rendering
  final bool isGoogleResult;

  // Custom Form
  final List<Map<String, dynamic>>? customForm;
  final bool allowStaffAssignment;
  final List<int> assignedEmployeeIds;

  // Business address (for display + booking payload)
  final int? businessAddressId;
  final String? businessAddress;
  final String? businessCity;

  ServiceSearchItem({
    required this.serviceId,
    required this.serviceName,
    required this.servicePrice,
    this.serviceImage,
    this.serviceProfileImage,
    this.serviceDescription,
    this.serviceDuration,
    required this.businessId,
    required this.businessName,
    this.businessProfileImage,
    this.businessBannerImage,
    this.isGoogleResult = false,
    this.customForm,
    this.allowStaffAssignment = false,
    this.assignedEmployeeIds = const [],
    this.businessAddressId,
    this.businessAddress,
    this.businessCity,
  });

  // Create from Business + Service
  factory ServiceSearchItem.fromBusinessAndService({
    required Business business,
    required Service service,
  }) {
    return ServiceSearchItem(
      serviceId: service.id,
      serviceName: service.name,
      servicePrice: service.price,
      serviceImage: service.image,
      serviceProfileImage: null,
      serviceDescription: service.description,
      serviceDuration: service.duration,
      businessId: business.id,
      businessName: business.name,
      businessProfileImage: business.profileImage,
      businessBannerImage: business.bannerImage,
      isGoogleResult: business.id < 0,
      customForm: service.customForm,
      allowStaffAssignment: service.allowStaffAssignment,
      assignedEmployeeIds: service.assignedEmployeeIds,
    );
  }
}
