
// ignore_for_file: deprecated_member_use

import 'dart:io';

import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';

import '../../shared/database_instance.dart';

class CategoriesPage extends StatefulWidget {
  final VoidCallback? onMenuPressed;

  const CategoriesPage({
    super.key,
    this.onMenuPressed,
  });

  @override
  State<CategoriesPage> createState() => _CategoriesPageState();
}

class _CategoriesPageState extends State<CategoriesPage>
    with SingleTickerProviderStateMixin {
  late final TabController _tabController;

  final ImagePicker _imagePicker = ImagePicker();

  static const Color primary = Color(0xFF4FA38D);
  static const Color accent = Color(0xFFFFB900);

  // EXPENSE CATEGORY ICONS
  final List<Map<String, dynamic>> _expenseIcons = [
    {'name': 'Food', 'icon': Icons.restaurant},
    {'name': 'Groceries', 'icon': Icons.local_grocery_store},
    {'name': 'Transport', 'icon': Icons.directions_car},
    {'name': 'Shopping', 'icon': Icons.shopping_bag},
    {'name': 'Housing', 'icon': Icons.home},
    {'name': 'Rent', 'icon': Icons.apartment},
    {'name': 'Health', 'icon': Icons.medical_services},
    {'name': 'Medicine', 'icon': Icons.medication},
    {'name': 'Education', 'icon': Icons.school},
    {'name': 'Books', 'icon': Icons.menu_book},
    {'name': 'Bills', 'icon': Icons.receipt_long},
    {'name': 'Electricity', 'icon': Icons.electric_bolt},
    {'name': 'Water', 'icon': Icons.water_drop},
    {'name': 'Internet', 'icon': Icons.wifi},
    {'name': 'Travel', 'icon': Icons.flight},
    {'name': 'Entertainment', 'icon': Icons.movie},
    {'name': 'Clothing', 'icon': Icons.checkroom},
    {'name': 'Beauty', 'icon': Icons.face_retouching_natural},
    {'name': 'Fitness', 'icon': Icons.fitness_center},
    {'name': 'Sports', 'icon': Icons.sports_soccer},
    {'name': 'Pets', 'icon': Icons.pets},
    {'name': 'Gifts', 'icon': Icons.card_giftcard},
    {'name': 'Family', 'icon': Icons.family_restroom},
    {'name': 'Mobile', 'icon': Icons.phone_android},
    {'name': 'Car', 'icon': Icons.directions_car_filled},
    {'name': 'Maintenance', 'icon': Icons.build},
    {'name': 'Insurance', 'icon': Icons.security},
    {'name': 'Donation', 'icon': Icons.volunteer_activism},
    {'name': 'Other', 'icon': Icons.category},
  ];

  // INCOME CATEGORY ICONS
  final List<Map<String, dynamic>> _incomeIcons = [
    {'name': 'Salary', 'icon': Icons.payments},
    {'name': 'Business', 'icon': Icons.business},
    {'name': 'Freelance', 'icon': Icons.laptop_mac},
    {'name': 'Investment', 'icon': Icons.trending_up},
    {'name': 'Interest', 'icon': Icons.account_balance},
    {'name': 'Rental', 'icon': Icons.real_estate_agent},
    {'name': 'Gift', 'icon': Icons.card_giftcard},
    {'name': 'Bonus', 'icon': Icons.stars},
    {'name': 'Commission', 'icon': Icons.handshake},
    {'name': 'Refund', 'icon': Icons.currency_exchange},
    {'name': 'Savings', 'icon': Icons.savings},
    {'name': 'Dividend', 'icon': Icons.show_chart},
    {'name': 'Pension', 'icon': Icons.elderly},
    {'name': 'Award', 'icon': Icons.emoji_events},
    {'name': 'Online', 'icon': Icons.language},
    {'name': 'Sales', 'icon': Icons.point_of_sale},
    {'name': 'Side Job', 'icon': Icons.work},
    {'name': 'Cash', 'icon': Icons.wallet},
    {'name': 'Other', 'icon': Icons.category},
  ];

  // EXPANDED COLOR PALETTE
  final List<Color> _colors = [
    const Color(0xFF4FA38D),
    const Color(0xFF2E7D32),
    const Color(0xFF66BB6A),
    const Color(0xFF00897B),
    const Color(0xFF26A69A),
    const Color(0xFF00ACC1),
    const Color(0xFF29B6F6),
    const Color(0xFF1976D2),
    const Color(0xFF3949AB),
    const Color(0xFF7E57C2),
    const Color(0xFF9575CD),
    const Color(0xFFAB47BC),
    const Color(0xFFD81B60),
    const Color(0xFFE887A5),
    const Color(0xFFE57373),
    const Color(0xFFC62828),
    const Color(0xFFEF6C00),
    const Color(0xFFFF9800),
    const Color(0xFFE6A04B),
    const Color(0xFFD4B64C),
    const Color(0xFF827717),
    const Color(0xFF795548),
    const Color(0xFF607D8B),
    const Color(0xFF546E7A),
  ];

  @override
  void initState() {
    super.initState();
    _tabController = TabController(length: 3, vsync: this);
  }

  @override
  void dispose() {
    _tabController.dispose();
    super.dispose();
  }

  List<Map<String, dynamic>> _getIconsForType(String type) {
    return type == 'Income' ? _incomeIcons : _expenseIcons;
  }

  IconData _getIcon(String name) {
    final allIcons = [
      ..._expenseIcons,
      ..._incomeIcons,
    ];

    for (final item in allIcons) {
      if (item['name'] == name) {
        return item['icon'] as IconData;
      }
    }

    return Icons.category;
  }

  Color _getColor(String hex) {
    try {
      final value = hex.replaceFirst('#', '');
      return Color(int.parse('FF$value', radix: 16));
    } catch (_) {
      return primary;
    }
  }

  String _colorToHex(Color color) {
    return '#${color.value.toRadixString(16).substring(2).toUpperCase()}';
  }

  // CONFIRM CATEGORY DELETION
  Future<void> _confirmDeleteCategory(dynamic category) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) {
        return AlertDialog(
          icon: const Icon(
            Icons.delete_outline,
            color: Colors.red,
            size: 32,
          ),
          title: const Text('Delete category?'),
          content: Text(
            'Are you sure you want to delete "${category.name}"?\n\n'
            'This category will disappear from your category list. '
            'Existing purchases, transactions, due-payment history, '
            'and financial reports will remain unchanged.',
          ),
          actions: [
            TextButton(
              onPressed: () {
                Navigator.pop(dialogContext, false);
              },
              child: const Text('Cancel'),
            ),
            FilledButton(
              style: FilledButton.styleFrom(
                backgroundColor: Colors.red,
                foregroundColor: Colors.white,
              ),
              onPressed: () {
                Navigator.pop(dialogContext, true);
              },
              child: const Text('Delete'),
            ),
          ],
        );
      },
    );

    if (confirmed != true || !mounted) return;

    try {
      await database.deleteCategory(category.id);

      if (!mounted) return;

      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            '"${category.name}" category deleted.',
          ),
        ),
      );
    } catch (e) {
      if (!mounted) return;

      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('Could not delete category: $e'),
        ),
      );
    }
  }

  // CONFIRM STORE DELETION
  Future<void> _confirmDeleteStore(dynamic store) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) {
        return AlertDialog(
          icon: const Icon(
            Icons.delete_outline,
            color: Colors.red,
            size: 32,
          ),
          title: const Text('Delete store?'),
          content: Text(
            'Are you sure you want to delete "${store.name}"?\n\n'
            'The saved store will be removed from your Stores list. '
            'Its saved image will also be removed.\n\n'
            'IMPORTANT: Existing purchases, store due records, '
            'due-payment history, and financial reports will NOT '
            'be deleted.',
          ),
          actions: [
            TextButton(
              onPressed: () {
                Navigator.pop(dialogContext, false);
              },
              child: const Text('Cancel'),
            ),
            FilledButton(
              style: FilledButton.styleFrom(
                backgroundColor: Colors.red,
                foregroundColor: Colors.white,
              ),
              onPressed: () {
                Navigator.pop(dialogContext, true);
              },
              child: const Text('Delete'),
            ),
          ],
        );
      },
    );

    if (confirmed != true || !mounted) return;

    try {
      final imagePath = await database.deleteStore(store.id);

      if (!mounted) return;

      bool imageRemoved = true;

      if (imagePath != null && imagePath.trim().isNotEmpty) {
        try {
          final appDirectory =
              await getApplicationDocumentsDirectory();

          final userId = DatabaseManager.instance.currentUserId;

          if (userId == null) {
            throw StateError('No active user database.');
          }

          final imageDirectory = p.normalize(
            p.absolute(
              p.join(
                appDirectory.path,
                'store_images_$userId',
              ),
            ),
          );

          final savedImagePath = p.normalize(
            p.absolute(imagePath),
          );

          final isInsideStoreImageDirectory = p.isWithin(
            imageDirectory,
            savedImagePath,
          );

          if (isInsideStoreImageDirectory) {
            final remainingStores =
                await database.watchStores().first;

            final imageStillUsed = remainingStores.any(
              (item) => item.imagePath == imagePath,
            );

            if (!imageStillUsed) {
              final imageFile = File(savedImagePath);

              if (await imageFile.exists()) {
                await imageFile.delete();
              }
            }
          }
        } catch (_) {
          imageRemoved = false;
        }
      }

      if (!mounted) return;

      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            imageRemoved
                ? '"${store.name}" store deleted. Purchase and payment history preserved.'
                : '"${store.name}" store deleted, but its image could not be removed.',
          ),
        ),
      );
    } catch (e) {
      if (!mounted) return;

      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('Could not delete store: $e'),
        ),
      );
    }
  }

  // ADD EXPENSE OR INCOME CATEGORY
  void _showAddCategoryDialog(String type) {
    final nameController = TextEditingController();

    final availableIcons = _getIconsForType(type);

    String selectedIcon = 'Other';
    Color selectedColor = _colors.first;

    showDialog(
      context: context,
      builder: (dialogContext) {
        return StatefulBuilder(
          builder: (context, setDialogState) {
            return AlertDialog(
              title: Text('Add $type Category'),
              content: SingleChildScrollView(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    TextField(
                      controller: nameController,
                      autofocus: true,
                      decoration: const InputDecoration(
                        labelText: 'Category name',
                        hintText: 'Enter category name',
                        border: OutlineInputBorder(),
                      ),
                    ),
                    const SizedBox(height: 20),

                    const Text(
                      'Choose an icon',
                      style: TextStyle(
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    const SizedBox(height: 5),
                    Text(
                      type == 'Expense'
                          ? 'Expense icons'
                          : 'Income icons',
                      style: TextStyle(
                        color: Colors.grey.shade600,
                        fontSize: 12,
                      ),
                    ),
                    const SizedBox(height: 12),

                    GridView.builder(
                      shrinkWrap: true,
                      physics: const NeverScrollableScrollPhysics(),
                      itemCount: availableIcons.length,
                      gridDelegate:
                          const SliverGridDelegateWithFixedCrossAxisCount(
                        crossAxisCount: 4,
                        crossAxisSpacing: 8,
                        mainAxisSpacing: 10,
                        childAspectRatio: 0.85,
                      ),
                      itemBuilder: (context, index) {
                        final item = availableIcons[index];
                        final name = item['name'] as String;
                        final icon = item['icon'] as IconData;

                        final selected = selectedIcon == name;

                        return InkWell(
                          onTap: () {
                            setDialogState(() {
                              selectedIcon = name;
                            });
                          },
                          borderRadius: BorderRadius.circular(12),
                          child: Container(
                            decoration: BoxDecoration(
                              color: selected
                                  ? selectedColor.withOpacity(0.15)
                                  : Colors.grey.withOpacity(0.06),
                              borderRadius: BorderRadius.circular(12),
                              border: Border.all(
                                color: selected
                                    ? selectedColor
                                    : Colors.grey.withOpacity(0.15),
                                width: selected ? 2 : 1,
                              ),
                            ),
                            child: Column(
                              mainAxisAlignment: MainAxisAlignment.center,
                              children: [
                                Icon(
                                  icon,
                                  size: 25,
                                  color: selected
                                      ? selectedColor
                                      : Colors.grey.shade700,
                                ),
                                const SizedBox(height: 5),
                                Padding(
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 2,
                                  ),
                                  child: Text(
                                    name,
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    textAlign: TextAlign.center,
                                    style: TextStyle(
                                      fontSize: 10,
                                      fontWeight: selected
                                          ? FontWeight.bold
                                          : FontWeight.normal,
                                    ),
                                  ),
                                ),
                              ],
                            ),
                          ),
                        );
                      },
                    ),

                    const SizedBox(height: 22),

                    const Text(
                      'Choose a color',
                      style: TextStyle(
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    const SizedBox(height: 12),

                    Wrap(
                      spacing: 12,
                      runSpacing: 12,
                      children: _colors.map((color) {
                        final selected = selectedColor == color;

                        return InkWell(
                          onTap: () {
                            setDialogState(() {
                              selectedColor = color;
                            });
                          },
                          borderRadius: BorderRadius.circular(30),
                          child: Container(
                            width: 36,
                            height: 36,
                            decoration: BoxDecoration(
                              color: color,
                              shape: BoxShape.circle,
                              border: selected
                                  ? Border.all(
                                      color: Theme.of(context)
                                          .colorScheme
                                          .onSurface,
                                      width: 2.5,
                                    )
                                  : null,
                            ),
                            child: selected
                                ? const Icon(
                                    Icons.check,
                                    color: Colors.white,
                                    size: 19,
                                  )
                                : null,
                          ),
                        );
                      }).toList(),
                    ),

                    const SizedBox(height: 20),

                    // CATEGORY PREVIEW
                    Center(
                      child: Column(
                        children: [
                          const Text(
                            'Preview',
                            style: TextStyle(
                              fontSize: 12,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                          const SizedBox(height: 8),
                          Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 16,
                              vertical: 12,
                            ),
                            decoration: BoxDecoration(
                              color: selectedColor.withOpacity(0.12),
                              borderRadius: BorderRadius.circular(14),
                            ),
                            child: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                CircleAvatar(
                                  radius: 18,
                                  backgroundColor:
                                      selectedColor.withOpacity(0.2),
                                  child: Icon(
                                    availableIcons.firstWhere(
                                      (item) =>
                                          item['name'] == selectedIcon,
                                      orElse: () => availableIcons.last,
                                    )['icon'] as IconData,
                                    color: selectedColor,
                                  ),
                                ),
                                const SizedBox(width: 10),
                                Text(
                                  nameController.text.trim().isEmpty
                                      ? 'Category name'
                                      : nameController.text.trim(),
                                  style: TextStyle(
                                    fontWeight: FontWeight.w600,
                                    color: selectedColor,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
              actions: [
                TextButton(
                  onPressed: () => Navigator.pop(dialogContext),
                  child: const Text('Cancel'),
                ),
                FilledButton(
                  onPressed: () async {
                    final name = nameController.text.trim();

                    if (name.isEmpty) {
                      ScaffoldMessenger.of(context).showSnackBar(
                        const SnackBar(
                          content: Text(
                            'Please enter a category name.',
                          ),
                        ),
                      );
                      return;
                    }

                    try {
                      await database.addCategory(
                        name: name,
                        type: type,
                        icon: selectedIcon,
                        color: _colorToHex(selectedColor),
                      );

                      if (dialogContext.mounted) {
                        Navigator.pop(dialogContext);
                      }
                    } catch (e) {
                      if (context.mounted) {
                        ScaffoldMessenger.of(context).showSnackBar(
                          SnackBar(
                            content: Text(
                              'Could not add category: $e',
                            ),
                          ),
                        );
                      }
                    }
                  },
                  child: const Text('Save'),
                ),
              ],
            );
          },
        );
      },
    ).then((_) {
      nameController.dispose();
    });
  }

  Future<String> _saveStoreImage(XFile image) async {
    final appDirectory =
        await getApplicationDocumentsDirectory();

    final userId = DatabaseManager.instance.currentUserId;

    if (userId == null) {
      throw StateError('No active user database.');
    }

    final imageDirectory = Directory(
      p.join(
        appDirectory.path,
        'store_images_$userId',
      ),
    );

    await imageDirectory.create(recursive: true);

    final extension = p.extension(image.path).isNotEmpty
        ? p.extension(image.path)
        : '.jpg';

    final fileName =
        'store_${DateTime.now().microsecondsSinceEpoch}$extension';

    final savedFile = await File(image.path).copy(
      p.join(imageDirectory.path, fileName),
    );

    return savedFile.path;
  }

  // ADD STORE
  void _showAddStoreDialog() {
    final nameController = TextEditingController();
    final noteController = TextEditingController();

    XFile? selectedImage;
    bool isSaving = false;

    showDialog(
      context: context,
      builder: (dialogContext) {
        return StatefulBuilder(
          builder: (context, setDialogState) {
            Future<void> pickImage() async {
              try {
                final image = await _imagePicker.pickImage(
                  source: ImageSource.gallery,
                  imageQuality: 80,
                  maxWidth: 1200,
                );

                if (image != null) {
                  setDialogState(() {
                    selectedImage = image;
                  });
                }
              } catch (e) {
                if (context.mounted) {
                  ScaffoldMessenger.of(context).showSnackBar(
                    SnackBar(
                      content: Text(
                        'Could not select image: $e',
                      ),
                    ),
                  );
                }
              }
            }

            return AlertDialog(
              title: const Text('Add Store'),
              content: SingleChildScrollView(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    GestureDetector(
                      onTap: isSaving ? null : pickImage,
                      child: Container(
                        width: 120,
                        height: 120,
                        decoration: BoxDecoration(
                          color: Theme.of(context)
                              .colorScheme
                              .surfaceContainerHighest,
                          borderRadius: BorderRadius.circular(16),
                        ),
                        clipBehavior: Clip.antiAlias,
                        child: selectedImage != null
                            ? Image.file(
                                File(selectedImage!.path),
                                fit: BoxFit.cover,
                              )
                            : Column(
                                mainAxisAlignment:
                                    MainAxisAlignment.center,
                                children: [
                                  Icon(
                                    Icons.add_a_photo_outlined,
                                    size: 32,
                                    color: Colors.grey.shade600,
                                  ),
                                  const SizedBox(height: 6),
                                  const Text(
                                    'Add image',
                                    style: TextStyle(fontSize: 12),
                                  ),
                                ],
                              ),
                      ),
                    ),
                    const SizedBox(height: 18),
                    TextField(
                      controller: nameController,
                      autofocus: true,
                      decoration: const InputDecoration(
                        labelText: 'Store name',
                        hintText: 'e.g. Agora, Shwapno',
                        border: OutlineInputBorder(),
                      ),
                    ),
                    const SizedBox(height: 12),
                    TextField(
                      controller: noteController,
                      maxLines: 2,
                      decoration: const InputDecoration(
                        labelText: 'Note (optional)',
                        border: OutlineInputBorder(),
                      ),
                    ),
                  ],
                ),
              ),
              actions: [
                TextButton(
                  onPressed: isSaving
                      ? null
                      : () => Navigator.pop(dialogContext),
                  child: const Text('Cancel'),
                ),
                FilledButton(
                  onPressed: isSaving
                      ? null
                      : () async {
                          final name = nameController.text.trim();

                          if (name.isEmpty) {
                            ScaffoldMessenger.of(context).showSnackBar(
                              const SnackBar(
                                content: Text(
                                  'Please enter a store name.',
                                ),
                              ),
                            );
                            return;
                          }

                          setDialogState(() {
                            isSaving = true;
                          });

                          try {
                            String? imagePath;

                            if (selectedImage != null) {
                              imagePath = await _saveStoreImage(
                                selectedImage!,
                              );
                            }

                            await database.addStore(
                              name: name,
                              imagePath: imagePath,
                              note: noteController.text.trim().isEmpty
                                  ? null
                                  : noteController.text.trim(),
                            );

                            if (dialogContext.mounted) {
                              Navigator.pop(dialogContext);
                            }
                          } catch (e) {
                            setDialogState(() {
                              isSaving = false;
                            });

                            if (context.mounted) {
                              ScaffoldMessenger.of(context).showSnackBar(
                                SnackBar(
                                  content: Text(
                                    'Could not add store: $e',
                                  ),
                                ),
                              );
                            }
                          }
                        },
                  child: isSaving
                      ? const SizedBox(
                          width: 18,
                          height: 18,
                          child: CircularProgressIndicator(
                            strokeWidth: 2,
                          ),
                        )
                      : const Text('Save'),
                ),
              ],
            );
          },
        );
      },
    ).then((_) {
      nameController.dispose();
      noteController.dispose();
    });
  }

  // EXPENSE AND INCOME CATEGORY GRID
  Widget _buildCategoryTab(String type) {
    return StreamBuilder(
      stream: database.watchCategories(type: type),
      builder: (context, snapshot) {
        if (snapshot.hasError) {
          return const Center(
            child: Text('Could not load categories.'),
          );
        }

        if (!snapshot.hasData) {
          return const Center(
            child: CircularProgressIndicator(),
          );
        }

        final categories = snapshot.data!;

        if (categories.isEmpty) {
          return Center(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(
                  Icons.category_outlined,
                  size: 55,
                  color: Colors.grey.shade400,
                ),
                const SizedBox(height: 12),
                Text(
                  'No $type categories yet',
                  style: TextStyle(
                    color: Colors.grey.shade600,
                  ),
                ),
                const SizedBox(height: 6),
                const Text(
                  'Tap + to add your first category.',
                ),
              ],
            ),
          );
        }

        return GridView.builder(
          padding: const EdgeInsets.fromLTRB(16, 18, 16, 90),
          gridDelegate:
              const SliverGridDelegateWithFixedCrossAxisCount(
            crossAxisCount: 3,
            crossAxisSpacing: 12,
            mainAxisSpacing: 12,
            childAspectRatio: 0.95,
          ),
          itemCount: categories.length,
          itemBuilder: (context, index) {
            final category = categories[index];
            final color = _getColor(category.color);

            return GestureDetector(
              behavior: HitTestBehavior.opaque,
              onLongPress: () {
                _confirmDeleteCategory(category);
              },
              child: Container(
                decoration: BoxDecoration(
                  color: color.withOpacity(0.12),
                  borderRadius: BorderRadius.circular(16),
                  border: Border.all(
                    color: color.withOpacity(0.18),
                  ),
                ),
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Container(
                      width: 48,
                      height: 48,
                      decoration: BoxDecoration(
                        color: color.withOpacity(0.18),
                        shape: BoxShape.circle,
                      ),
                      child: Icon(
                        _getIcon(category.icon),
                        color: color,
                        size: 25,
                      ),
                    ),
                    const SizedBox(height: 9),
                    Padding(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 5,
                      ),
                      child: Text(
                        category.name,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        textAlign: TextAlign.center,
                        style: const TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            );
          },
        );
      },
    );
  }

  // STORES GRID
  Widget _buildStoresTab() {
    return StreamBuilder(
      stream: database.watchStores(),
      builder: (context, snapshot) {
        if (snapshot.hasError) {
          return const Center(
            child: Text('Could not load stores.'),
          );
        }

        if (!snapshot.hasData) {
          return const Center(
            child: CircularProgressIndicator(),
          );
        }

        final stores = snapshot.data!;

        if (stores.isEmpty) {
          return Center(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(
                  Icons.store_outlined,
                  size: 60,
                  color: Colors.grey.shade400,
                ),
                const SizedBox(height: 12),
                Text(
                  'No stores added yet',
                  style: TextStyle(
                    color: Colors.grey.shade600,
                    fontWeight: FontWeight.w500,
                  ),
                ),
                const SizedBox(height: 6),
                const Text(
                  'Add stores where you usually shop.',
                ),
              ],
            ),
          );
        }

        return GridView.builder(
          padding: const EdgeInsets.fromLTRB(16, 18, 16, 90),
          gridDelegate:
              const SliverGridDelegateWithFixedCrossAxisCount(
            crossAxisCount: 2,
            crossAxisSpacing: 14,
            mainAxisSpacing: 14,
            childAspectRatio: 0.95,
          ),
          itemCount: stores.length,
          itemBuilder: (context, index) {
            final store = stores[index];

            return GestureDetector(
              behavior: HitTestBehavior.opaque,
              onLongPress: () {
                _confirmDeleteStore(store);
              },
              child: Container(
                decoration: BoxDecoration(
                  color: Theme.of(context).colorScheme.surface,
                  borderRadius: BorderRadius.circular(16),
                  border: Border.all(
                    color: Theme.of(context)
                        .dividerColor
                        .withOpacity(0.4),
                  ),
                ),
                clipBehavior: Clip.antiAlias,
                child: Column(
                  children: [
                    Expanded(
                      child: SizedBox(
                        width: double.infinity,
                        child: store.imagePath != null &&
                                store.imagePath!.isNotEmpty
                            ? Image.file(
                                File(store.imagePath!),
                                fit: BoxFit.cover,
                                errorBuilder: (context, error, stackTrace) {
                                  return _storeImagePlaceholder();
                                },
                              )
                            : _storeImagePlaceholder(),
                      ),
                    ),
                    Padding(
                      padding: const EdgeInsets.all(10),
                      child: Column(
                        children: [
                          Text(
                            store.name,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            textAlign: TextAlign.center,
                            style: const TextStyle(
                              fontWeight: FontWeight.w600,
                              fontSize: 13,
                            ),
                          ),
                          if (store.note != null &&
                              store.note!.isNotEmpty) ...[
                            const SizedBox(height: 3),
                            Text(
                              store.note!,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                color: Colors.grey.shade600,
                                fontSize: 11,
                              ),
                            ),
                          ],
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            );
          },
        );
      },
    );
  }

  Widget _storeImagePlaceholder() {
    return Container(
      color: Colors.grey.withOpacity(0.10),
      child: Center(
        child: Icon(
          Icons.store_outlined,
          size: 48,
          color: Colors.grey.shade500,
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        backgroundColor: primary,
        foregroundColor: Colors.white,
        centerTitle: true,
        elevation: 0,
        scrolledUnderElevation: 0,
        toolbarHeight: 64,
        shape: const RoundedRectangleBorder(
          borderRadius: BorderRadius.vertical(
            bottom: Radius.circular(30),
          ),
        ),
        leading: IconButton(
          onPressed: widget.onMenuPressed,
          icon: const Icon(Icons.menu),
        ),
        title: const Text(
          'Categories & Stores',
          style: TextStyle(
            fontSize: 21,
            fontWeight: FontWeight.w600,
          ),
        ),
        bottom: PreferredSize(
          preferredSize: const Size.fromHeight(48),
          child: TabBar(
            controller: _tabController,
            dividerColor: Colors.transparent,
            indicatorColor: accent,
            indicatorWeight: 4,
            indicatorSize: TabBarIndicatorSize.label,
            labelColor: Colors.white,
            labelStyle: const TextStyle(
              fontSize: 14,
              fontWeight: FontWeight.bold,
            ),
            unselectedLabelColor: Colors.white70,
            unselectedLabelStyle: const TextStyle(
              fontSize: 14,
              fontWeight: FontWeight.w500,
            ),
            tabs: const [
              Tab(text: 'Expense'),
              Tab(text: 'Income'),
              Tab(text: 'Stores'),
            ],
          ),
        ),
      ),
      body: TabBarView(
        controller: _tabController,
        children: [
          _buildCategoryTab('Expense'),
          _buildCategoryTab('Income'),
          _buildStoresTab(),
        ],
      ),
      floatingActionButton: FloatingActionButton(
        onPressed: () {
          switch (_tabController.index) {
            case 0:
              _showAddCategoryDialog('Expense');
              break;
            case 1:
              _showAddCategoryDialog('Income');
              break;
            case 2:
              _showAddStoreDialog();
              break;
          }
        },
        shape: const CircleBorder(),
        child: const Icon(Icons.add),
      ),
    );
  }
}
