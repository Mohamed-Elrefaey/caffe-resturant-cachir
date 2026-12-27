import 'package:flutter/material.dart';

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
          title: const Text('لوحة الإدارة'),
          leading: IconButton(
            icon: const Icon(Icons.arrow_forward),
            tooltip: 'رجوع للكاشير',
            onPressed: () => Navigator.of(context).pop(),
          ),
          actions: [
            TextButton.icon(
              onPressed: () => Navigator.of(context).pop(),
              icon: const Icon(Icons.logout, color: Colors.white),
              label: const Text(
                'تسجيل خروج الإدارة',
                style: TextStyle(color: Colors.white),
              ),
            ),
          ],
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
