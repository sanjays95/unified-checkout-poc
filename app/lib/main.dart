// Every Flutter file that uses UI widgets imports this package. It gives you
// things like Widget, StatelessWidget, StatefulWidget, Scaffold, Text, etc.
import 'package:flutter/material.dart';

// Importing our own files works just like importing packages, but with a
// relative path. This is the screen we navigate to when "Checkout" is tapped.
import 'checkout_webview_page.dart';

/// `main()` is the entry point of every Dart program — exactly like `main`
/// in C/Java. `runApp()` is a Flutter function that takes a Widget (your
/// whole app) and draws it onto the screen.
void main() {
  runApp(const UnifiedCheckoutPocApp());
}

/// This is the root widget of the app.
///
/// A `StatelessWidget` is a widget with no mutable data of its own — it just
/// describes *what* to draw based on the arguments (constructor params) it
/// was given. If nothing about it changes over time, StatelessWidget is the
/// right choice.
class UnifiedCheckoutPocApp extends StatelessWidget {
  // `const` constructor + `super.key` is Flutter boilerplate that lets the
  // framework efficiently figure out which widgets changed between rebuilds.
  // You'll see this pattern on almost every widget you write.
  const UnifiedCheckoutPocApp({super.key});

  // Every widget must implement `build(BuildContext context)`. Flutter calls
  // this method whenever it needs to know what pixels to draw. `context` is
  // a handle to where this widget sits in the widget tree — you'll pass it
  // around a lot (e.g. to Navigator.of(context)).
  @override
  Widget build(BuildContext context) {
    // MaterialApp wires up app-wide things: theme, the "Material Design"
    // look and feel, navigation, etc. `home:` is the first screen shown.
    return MaterialApp(
      title: 'Unified Checkout POC',
      theme: ThemeData(colorSchemeSeed: Colors.indigo, useMaterial3: true),
      home: const HomePage(),
    );
  }
}

/// One line item in the cart: a name and a fixed price. `const` on the class
/// (see `const CartItem(...)` below) means these objects are built once at
/// compile time, not re-created on every rebuild.
class CartItem {
  final String name;
  final double price;
  final IconData icon;

  const CartItem(this.name, this.price, this.icon);
}

/// The cart contents for this POC. Static/hardcoded on purpose — a real app
/// would load this from a product catalog, but fixed values are enough to
/// exercise the Unified Checkout integration.
const List<CartItem> kCartItems = [
  CartItem('Wireless Mouse', 12.00, Icons.mouse_outlined),
  CartItem('Mechanical Keyboard', 45.00, Icons.keyboard_outlined),
  CartItem('USB-C Hub', 19.00, Icons.cable_outlined),
];

const String kCartCurrency = 'USD';

/// The first screen: a static shopping cart. Since `kCartItems` never
/// changes while the app runs, this screen has no mutable data of its own —
/// that's why it's a `StatelessWidget` rather than a `StatefulWidget` (contrast
/// with the old amount/currency version of this screen, which needed
/// `setState` to remember what you typed/picked).
class HomePage extends StatelessWidget {
  const HomePage({super.key});

  @override
  Widget build(BuildContext context) {
    // `fold` walks the list once, accumulating a running total — same idea
    // as reduce()/sum() in other languages.
    final total = kCartItems.fold<double>(0, (sum, item) => sum + item.price);

    return Scaffold(
      appBar: AppBar(title: const Text('Cart')),
      body: Column(
        children: [
          // Expanded makes the list take up all the vertical space that's
          // left over after the total/checkout bar below claims its own
          // space — without it, an unbounded ListView inside a Column would
          // throw a layout error.
          Expanded(
            child: ListView.separated(
              padding: const EdgeInsets.all(16),
              itemCount: kCartItems.length,
              separatorBuilder: (context, index) => const Divider(),
              itemBuilder: (context, index) {
                final item = kCartItems[index];
                return ListTile(
                  leading: Icon(item.icon),
                  title: Text(item.name),
                  trailing: Text(
                    '\$${item.price.toStringAsFixed(2)}',
                    style: const TextStyle(fontWeight: FontWeight.w600),
                  ),
                );
              },
            ),
          ),
          // SafeArea keeps this bar clear of notches/home-indicator areas on
          // real devices.
          SafeArea(
            top: false,
            child: Padding(
              padding: const EdgeInsets.fromLTRB(16, 12, 16, 16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      const Text(
                        'Total',
                        style: TextStyle(fontWeight: FontWeight.bold, fontSize: 18),
                      ),
                      Text(
                        '\$${total.toStringAsFixed(2)} $kCartCurrency',
                        style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 18),
                      ),
                    ],
                  ),
                  const SizedBox(height: 12),
                  FilledButton(
                    // One tap straight from the cart to the checkout
                    // WebView — no amount/currency entry in between.
                    onPressed: () {
                      // Navigator manages the stack of screens (like browser
                      // history). `.push()` adds a new screen on top of this
                      // one. `MaterialPageRoute` describes a screen
                      // transition using Android/iOS-appropriate animations,
                      // and `builder:` is a function that creates the
                      // destination widget.
                      Navigator.of(context).push(
                        MaterialPageRoute(
                          builder: (_) => CheckoutWebViewPage(
                            amount: total.toStringAsFixed(2),
                            currency: kCartCurrency,
                          ),
                        ),
                      );
                    },
                    child: const Padding(
                      padding: EdgeInsets.symmetric(vertical: 12),
                      child: Text('Checkout'),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}
