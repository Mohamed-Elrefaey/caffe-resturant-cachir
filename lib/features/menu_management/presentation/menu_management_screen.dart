import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import 'categories_tab.dart';
import 'products_tab.dart';
import 'sections_tab.dart';
import 'tables_tab.dart';

class MenuManagementScreen extends StatelessWidget {
  const MenuManagementScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return DefaultTabController(
      length: 4,
      child: Scaffold(
        appBar: AppBar(
          title: const Text('إدارة القائمة'),
          leading: IconButton(
            icon: const Icon(Icons.arrow_forward),
            onPressed: () => context.go('/home'),
          ),
          bottom: const TabBar(
            tabs: [
              Tab(text: 'الأقسام'),
              Tab(text: 'الطاولات'),
              Tab(text: 'الفئات'),
              Tab(text: 'المنتجات'),
            ],
          ),
        ),
        body: const TabBarView(
          children: [
            SectionsTab(),
            TablesTab(),
            CategoriesTab(),
            ProductsTab(),
          ],
        ),
      ),
    );
  }
}
