import 'dart:convert';
import 'dart:io';

import 'package:cafe_pos/core/settings/app_settings.dart';
import 'package:cafe_pos/features/orders/application/order_workflow_service.dart';
import 'package:cafe_pos/core/database/tables.dart';
import 'package:cafe_pos/features/printing/print_models.dart';
import 'package:cafe_pos/features/printing/thermal_receipt_renderer.dart';
import 'package:flutter_test/flutter_test.dart';

import 'support/test_env.dart';

/// Runs the real workflow (send, additional batch, pay, reprint) for every
/// order type, then renders every stored print job with the real templates at
/// the paper width configured on its printer. PDFs are written to
/// build/receipt_previews for visual/automated inspection.
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  final out = Directory('build/receipt_previews');

  setUpAll(() {
    if (out.existsSync()) out.deleteSync(recursive: true);
    out.createSync(recursive: true);
  });

  for (final paper in [58, 80]) {
    for (final lang in ['en', 'ar']) {
      test('render all templates — ${paper}mm / $lang', () async {
        final env = await TestEnv.create(
          PrintMode.categoryBased,
          appSettings: fullRestaurant(lang, PrintMode.categoryBased),
        );
        addTearDown(env.db.close);
        final fonts = await ThermalFonts.load();

        final burgers = await env.category(
          'Burgers',
          CategoryDepartment.kitchen,
        );
        final pizza = await env.category('Pizza', CategoryDepartment.kitchen);
        final drinks = await env.category('Drinks', CategoryDepartment.bar);
        await env.printerOf(PrinterType.customer, 'CUST', paperWidth: paper);
        await env.printerOf(PrinterType.mainKitchen, 'KIT', paperWidth: paper);
        await env.printerOf(PrinterType.mainBar, 'BAR', paperWidth: paper);
        await env.printerOf(
          PrinterType.category,
          'PIZZA-P',
          name: 'Pizza Station',
          categoryIds: [pizza],
          paperWidth: paper,
        );

        final longBurger = await env.product(
          'Double Beef Burger With Extra Cheese',
          burgers,
          price: 12000,
        );
        final shawerma = await env.product(
          'شاورما فراخ سوري',
          burgers,
          price: 9000,
        );
        final pizzaP = await env.product(
          'Pizza Margherita',
          pizza,
          price: 18000,
        );
        final capp = await env.product('Cappuccino', drinks, price: 4500);
        final juice = await env.product(
          'عصير برتقال فريش',
          drinks,
          price: 3000,
        );
        final mixed = await env.product(
          'برجر Double Beef',
          burgers,
          price: 15000,
        );

        Future<void> fill(String order) async {
          await env.add(
            order,
            longBurger,
            2,
            notes: 'no onion, no pickles',
            mods: [
              ('Extra Cheese', ModifierKindName.extra, 1000),
              ('Extra Sauce', ModifierKindName.extra, 500),
            ],
          );
          await env.add(
            order,
            pizzaP,
            1,
            notes: 'Cut into 8 pieces',
            mods: [
              ('Large', ModifierKindName.choice, 3000),
              ('No Olives', ModifierKindName.extra, 0),
            ],
          );
          await env.add(
            order,
            capp,
            2,
            mods: [('كبير', ModifierKindName.choice, 1000)],
          );
        }

        // Dine-in: batch 1, additional batch 2, pay (receipt only), reprint.
        final table = await env.table('طاولة 5');
        final dineIn = await env.order(tableId: table.id);
        await fill(dineIn);
        await env.send(dineIn);
        await env.add(dineIn, shawerma, 1, notes: 'بدون ثومية');
        await env.add(dineIn, juice, 1);
        await env.send(dineIn);
        await env.service.payOrder(
          orderId: dineIn,
          employeeId: env.employeeId,
          cashierName: 'Ahmed أحمد',
          sendNewItems: false,
          payment: const PaymentInput(
            method: PaymentMethod.cash,
            total: 79940,
            discount: 1000,
            taxBasisPoints: 1400,
            cashReceived: 80000,
          ),
        );
        final firstKitchen = (await env.jobs(
          dineIn,
        )).firstWhere((j) => j.ticketType == 'kitchen');
        await env.service.reprintJob(firstKitchen.id);

        // Takeaway: Pay & Send.
        final takeaway = await env.order(type: OrderType.takeaway);
        await fill(takeaway);
        await env.add(
          takeaway,
          mixed,
          1,
          mods: [
            ('بدون بصل', ModifierKindName.choice, 0),
            ('Extra جبنة', ModifierKindName.extra, 1000),
          ],
        );
        await env.service.payOrder(
          orderId: takeaway,
          employeeId: env.employeeId,
          cashierName: 'Ahmed',
          sendNewItems: true,
          payment: const PaymentInput(
            method: PaymentMethod.card,
            total: 59000,
            cardReceived: 59000,
          ),
        );

        // Delivery: Pay & Send with customer info (building/floor absent).
        final delivery = await env.order(type: OrderType.delivery);
        await fill(delivery);
        await env.add(delivery, mixed, 1);
        await env.service.payOrder(
          orderId: delivery,
          employeeId: env.employeeId,
          cashierName: 'Ahmed',
          sendNewItems: true,
          payment: const PaymentInput(
            method: PaymentMethod.cash,
            total: 61500,
            cashReceived: 61500,
            deliveryFee: 2500,
            customerName: 'Mohamed Ali محمد',
            customerPhone: '01012345678',
            customerAddress: '12 شارع التحرير، الدقي، الجيزة',
            notes: 'Ring the bell twice',
          ),
        );

        var rendered = 0;
        for (final (label, orderId) in [
          ('dinein', dineIn),
          ('takeaway', takeaway),
          ('delivery', delivery),
        ]) {
          for (final job in await env.jobs(orderId)) {
            final doc = await env.service.renderJob(job, fonts: fonts);
            final bytes = await doc.save();
            final pages = RegExp(
              r'/Type\s*/Page[^s]',
            ).allMatches(latin1.decode(bytes)).length;
            expect(pages, 1, reason: '${job.id} must be a single roll page');
            final batch = job.batchId == null
                ? ''
                : '_b${job.batchId!.split('-b').last}';
            final suffix = job.id.endsWith('-r1') ? '_reprint' : '';
            File(
              '${out.path}/${paper}mm_${lang}_${label}_${job.ticketType}'
              '$batch$suffix.pdf',
            ).writeAsBytesSync(bytes);
            rendered++;
          }
        }
        // dine-in: 3 jobs ×2 batches (kitchen,bar,pizza | kitchen,bar) + receipt + reprint
        expect(rendered, greaterThanOrEqualTo(14));

        // Delivery receipt data carries customer info; kitchen data doesn't.
        final d = await env.service.receiptData(delivery, 'Ahmed', false);
        expect(d.delivery!.name, 'Mohamed Ali محمد');
        expect(d.delivery!.address, contains('التحرير'));
        expect(d.deliveryFee, 2500);
        final deliveryKitchen = (await env.jobs(
          delivery,
        )).firstWhere((j) => j.ticketType == 'kitchen');
        final payload =
            jsonDecode(deliveryKitchen.payload) as Map<String, dynamic>;
        expect(payload['orderType'], 'delivery');
        expect(payload.toString(), isNot(contains('01012345678')));
      });
    }
  }

  test('legacy payloads (before template redesign) still render', () async {
    final fonts = await ThermalFonts.load();
    final r = ThermalReceiptRenderer(
      restaurant: const RestaurantInfo(name: 'X'),
      fonts: fonts,
      profile: PrinterProfile.forWidthMm(58),
      language: 'ar',
    );
    final data = TicketData.fromPayload('kitchen', {
      'label': 'مطبخ',
      'orderNumber': 7,
      'table': 'طاولة 1',
      'waiter': 'x',
      'sentAt': DateTime.now().toUtc().toIso8601String(),
      'batchNumber': 1,
      'items': [
        {
          'name': 'Tea',
          'qty': 2,
          'mods': ['Large'],
          'notes': '',
        },
      ],
    });
    expect(data.lines.single.modifiers.single.name, 'Large');
    expect(
      (await (await r.renderKitchenTicket(data)).save()).isNotEmpty,
      isTrue,
    );
  });

  test(
    'restaurant info comes from settings; missing fields are dropped',
    () async {
      final full = await OrderWorkflowService.restaurantInfo(
        fullRestaurant('en', PrintMode.mainPrinter),
      );
      expect(full.name, 'Caffe & Resturant');
      expect(full.addressLines, [
        '123 El Geish St.',
        'Shibin El Kom, Menoufia',
      ]);
      expect(full.phones, ['01000000000', '01100000000', '01200000000']);
      expect(full.whatsapp, '01000000000');
      expect(full.website, 'www.caffe.example');
      expect(full.logoBytes, isNotNull);

      final bare = await OrderWorkflowService.restaurantInfo(
        const AppSettings(
          businessName: 'Bare',
          footerMessage: '',
          logoPath: 'missing.png',
        ),
      );
      expect(bare.addressLines, isEmpty);
      expect(bare.phones, isEmpty);
      expect(bare.whatsapp, isEmpty);
      expect(bare.logoBytes, isNull, reason: 'missing logo file is skipped');
    },
  );

  // Header/logo matrix: every logo shape (plus none) on both widths, for a
  // customer receipt and a station ticket.
  for (final paper in [58, 80]) {
    for (final logo in ['none', 'small', 'large', 'wide', 'tall', 'real']) {
      test('header + logo "$logo" — ${paper}mm', () async {
        final fonts = await ThermalFonts.load();
        final path = switch (logo) {
          'none' => '',
          'real' => 'assets/branding/logo.png',
          _ => 'test/fixtures/logos/$logo.png',
        };
        final info = await OrderWorkflowService.restaurantInfo(
          fullRestaurant('en', PrintMode.mainPrinter).copyWith(logoPath: path),
        );
        final r = ThermalReceiptRenderer(
          restaurant: info,
          fonts: fonts,
          profile: PrinterProfile.forWidthMm(paper),
          language: 'en',
        );
        final receipt = await r.renderCustomerReceipt(
          ReceiptData(
            orderNumber: 125,
            orderType: OrderType.dineIn,
            tableName: '12',
            dateTime: DateTime.utc(2026, 9, 28, 18, 50),
            cashier: 'Ahmed',
            lines: const [
              ReceiptLine(
                name: 'Burger',
                quantity: 2,
                unitPrice: 12000,
                lineTotal: 24000,
              ),
            ],
            subtotal: 24000,
            total: 24000,
            paymentMethod: PaymentMethod.cash,
            cashReceived: 30000,
          ),
        );
        final ticket = await r.renderKitchenTicket(
          TicketData(
            kind: TicketKind.kitchen,
            orderNumber: 125,
            orderType: OrderType.dineIn,
            tableName: '12',
            dateTime: DateTime.utc(2026, 9, 28, 18, 45),
            batchNumber: 2,
            lines: const [TicketLine('Burger', 2)],
          ),
        );
        out.createSync(recursive: true);
        File(
          '${out.path}/header_${paper}mm_${logo}_receipt.pdf',
        ).writeAsBytesSync(await receipt.save());
        File(
          '${out.path}/header_${paper}mm_${logo}_ticket.pdf',
        ).writeAsBytesSync(await ticket.save());
      });
    }
  }

  extraRenderTests(out);
}

/// Full settings used as the baseline for the one-field-removed matrix.
AppSettings everyField() =>
    fullRestaurant('en', PrintMode.mainPrinter).copyWith(
      instagram: 'instagram.com/caffe',
      taxNumber: '123-456-789',
      commercialRegistration: 'CR-9988',
      footerMessage: 'Enjoy your meal',
      currencySymbol: 'EGP',
    );

AppSettings without(String field) {
  final s = everyField();
  return switch (field) {
    'logo' => s.copyWith(logoPath: ''),
    'name' => s.copyWith(businessName: ''),
    'address' => s.copyWith(address: ''),
    'phone' => s.copyWith(phone: ''),
    'secondaryPhone' => s.copyWith(secondaryPhone: ''),
    'whatsapp' => s.copyWith(whatsapp: ''),
    'website' => s.copyWith(website: ''),
    'facebook' => s.copyWith(facebook: ''),
    'instagram' => s.copyWith(instagram: ''),
    'taxNumber' => s.copyWith(taxNumber: ''),
    'cr' => s.copyWith(commercialRegistration: ''),
    'footer' => s.copyWith(footerMessage: ''),
    'currency' => s.copyWith(currencySymbol: ''),
    'all' => const AppSettings(
      businessName: '',
      footerMessage: '',
      currencySymbol: '',
      language: 'en',
    ),
    _ => s,
  };
}

const emptyFields = [
  'none',
  'logo',
  'name',
  'address',
  'phone',
  'secondaryPhone',
  'whatsapp',
  'website',
  'facebook',
  'instagram',
  'taxNumber',
  'cr',
  'footer',
  'currency',
  'all',
];

ReceiptData sampleReceipt({DeliveryInfo? delivery, int fee = 0}) => ReceiptData(
  orderNumber: 127,
  orderType: delivery == null ? OrderType.dineIn : OrderType.delivery,
  tableName: delivery == null ? '12' : '',
  dateTime: DateTime.utc(2026, 9, 28, 18, 50),
  cashier: 'Ahmed',
  lines: const [
    ReceiptLine(
      name: 'Burger',
      quantity: 2,
      unitPrice: 12000,
      lineTotal: 24000,
    ),
    ReceiptLine(name: 'Pizza', quantity: 1, unitPrice: 18000, lineTotal: 18000),
    ReceiptLine(name: 'Fries', quantity: 1, unitPrice: 5000, lineTotal: 5000),
  ],
  subtotal: 47000,
  deliveryFee: fee,
  total: 47000 + fee,
  paymentMethod: PaymentMethod.cash,
  cashReceived: 47000 + fee,
  delivery: delivery,
);

void extraRenderTests(Directory out) {
  for (final field in emptyFields) {
    test('settings field removed: $field', () async {
      final fonts = await ThermalFonts.load();
      final r = ThermalReceiptRenderer(
        restaurant: await OrderWorkflowService.restaurantInfo(without(field)),
        fonts: fonts,
        profile: PrinterProfile.forWidthMm(80),
        language: 'en',
      );
      out.createSync(recursive: true);
      File('${out.path}/empty_${field}_receipt.pdf').writeAsBytesSync(
        await (await r.renderCustomerReceipt(sampleReceipt())).save(),
      );
      File('${out.path}/empty_${field}_ticket.pdf').writeAsBytesSync(
        await (await r.renderKitchenTicket(
          TicketData(
            kind: TicketKind.kitchen,
            orderNumber: 127,
            orderType: OrderType.dineIn,
            tableName: '12',
            dateTime: DateTime.utc(2026, 9, 28, 18, 45),
            lines: const [TicketLine('Burger', 2)],
          ),
        )).save(),
      );
    });
  }

  for (final paper in [58, 80]) {
    test('delivery receipt full / minimal info — ${paper}mm', () async {
      final fonts = await ThermalFonts.load();
      final r = ThermalReceiptRenderer(
        restaurant: await OrderWorkflowService.restaurantInfo(everyField()),
        fonts: fonts,
        profile: PrinterProfile.forWidthMm(paper),
        language: 'en',
      );
      const full = DeliveryInfo(
        name: 'Mohamed Ahmed',
        phone: '01099999999',
        address: '14 El Bahr St., 3rd floor, Apt 7, Shibin El Kom',
        notes: 'Call on arrival',
      );
      const minimal = DeliveryInfo(
        name: 'Mohamed Ahmed',
        phone: '01099999999',
        address: '14 El Bahr St., 3rd floor, Apt 7, Shibin El Kom',
      );
      out.createSync(recursive: true);
      File('${out.path}/deliveryinfo_${paper}mm_full.pdf').writeAsBytesSync(
        await (await r.renderDeliveryReceipt(
          sampleReceipt(delivery: full, fee: 3000),
        )).save(),
      );
      File('${out.path}/deliveryinfo_${paper}mm_min.pdf').writeAsBytesSync(
        await (await r.renderDeliveryReceipt(
          sampleReceipt(delivery: minimal),
        )).save(),
      );
    });
  }
}

AppSettings fullRestaurant(String lang, PrintMode mode) => AppSettings(
  businessName: 'Caffe & Resturant',
  address: '123 El Geish St.\nShibin El Kom, Menoufia',
  phone: '01000000000 / 01100000000',
  secondaryPhone: '01200000000',
  whatsapp: '01000000000',
  website: 'www.caffe.example',
  facebook: 'fb.com/caffe',
  logoPath: 'assets/branding/logo.png',
  footerMessage: '',
  language: lang,
  printMode: mode.name,
);
