class RouteNames {
  static const String login = '/login';
  static const String dashboard = '/dashboard';
  static const String orders = '/orders';
  static const String catalog = '/catalog';
  static const String collections = '/catalog/collections';
  static const String categories = '/catalog/categories';
  static const String banners = '/catalog/banners';
  static const String merchandising = '/catalog/merchandising';
  static const String brands = '/catalog/brands';
  static const String sellers = '/users';
  static const String customers = '/customers';
  static const String accessControl = '/access-control';
  static const String partnerLeads = '/partner-leads';
  static const String bulkEnquiries = '/bulk-enquiries';
  static const String marketing = '/marketing';
  static const String marketingOrders = '/marketing/orders';
  static const String marketingCampaigns = '/marketing/campaigns';
  static const String marketingReports = '/marketing/reports';
  static const String marketingSync = '/marketing/sync';
  static const String inventory = '/inventory';
  static const String settlements = '/settlements';

  static String routeForMarketingTab(int tabIndex) {
    switch (tabIndex) {
      case 1:
        return marketingOrders;
      case 2:
        return marketingCampaigns;
      case 3:
        return marketingReports;
      case 4:
        return marketingSync;
      default:
        return marketing;
    }
  }

  static String routeForCatalogSubTab(int subTab) {
    switch (subTab) {
      case 1:
        return collections;
      case 2:
        return categories;
      case 3:
        return banners;
      case 4:
        return merchandising;
      case 5:
        return brands;
      default:
        return catalog;
    }
  }

  static String routeForNav(int navIndex, {int catalogSubTab = 0}) {
    switch (navIndex) {
      case 1:
      case 2:
      case 3:
        return routeForCatalogSubTab(navIndex == 1 ? catalogSubTab : navIndex - 1);
      case 4:
        return sellers;
      case 5:
        return orders;
      case 6:
        return customers;
      case 7:
        return accessControl;
      case 8:
        return partnerLeads;
      case 9:
        return bulkEnquiries;
      case 10:
        return marketing;
      default:
        return dashboard;
    }
  }
}
