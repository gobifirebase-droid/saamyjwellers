import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:provider/provider.dart';
import 'package:sj_app/core/theme/app_theme.dart';
import 'package:sj_app/core/widgets/admin_page_scaffold.dart';
import 'package:sj_app/data/models/user_model.dart';
import 'package:sj_app/data/services/auth_service.dart';
import 'package:sj_app/data/services/password_hasher.dart';
import 'package:sj_app/state/auth_controller.dart';

class AdminUsersScreen extends StatefulWidget {
  const AdminUsersScreen({super.key});

  @override
  State<AdminUsersScreen> createState() => _AdminUsersScreenState();
}

class _AdminUsersScreenState extends State<AdminUsersScreen> {
  late final AuthService _service;
  final _nameFilterCtrl = TextEditingController();
  final _usernameFilterCtrl = TextEditingController();
  final _mobileFilterCtrl = TextEditingController();
  String _nameFilter = '';
  String _usernameFilter = '';
  String _mobileFilter = '';
  bool _filtersVisible = false;

  bool get _hasActiveFilters =>
      _nameFilter.trim().isNotEmpty || _usernameFilter.trim().isNotEmpty || _mobileFilter.trim().isNotEmpty;

  @override
  void initState() {
    super.initState();
    _service = context.read<AuthService>();
  }

  @override
  void dispose() {
    _nameFilterCtrl.dispose();
    _usernameFilterCtrl.dispose();
    _mobileFilterCtrl.dispose();
    super.dispose();
  }

  List<UserModel> _filtered(List<UserModel> users) {
    final nameQ = _nameFilter.trim().toLowerCase();
    final userQ = _usernameFilter.trim().toLowerCase();
    final mobileQ = _mobileFilter.trim().toLowerCase();
    final mobileDigitsQ = mobileQ.replaceAll(RegExp(r'\D'), '');

    return users.where((u) {
      if (nameQ.isNotEmpty && !u.name.toLowerCase().contains(nameQ)) {
        return false;
      }
      if (userQ.isNotEmpty && u.username.toLowerCase() != userQ) {
        return false;
      }
      if (mobileQ.isNotEmpty) {
        final contact = u.contact.toLowerCase();
        final contactDigits = contact.replaceAll(RegExp(r'\D'), '');
        final exactText = contact == mobileQ;
        final exactDigits = mobileDigitsQ.isNotEmpty && contactDigits == mobileDigitsQ;
        if (!exactText && !exactDigits) return false;
      }
      return true;
    }).toList();
  }

  void _clearFilters() {
    setState(() {
      _nameFilterCtrl.clear();
      _usernameFilterCtrl.clear();
      _mobileFilterCtrl.clear();
      _nameFilter = '';
      _usernameFilter = '';
      _mobileFilter = '';
    });
  }

  Future<void> _editUser(UserModel user) async {
    final nameCtrl = TextEditingController(text: user.name);
    final userCtrl = TextEditingController(text: user.username);
    final passCtrl = TextEditingController();
    final contactCtrl = TextEditingController(text: user.contact);
    final formKey = GlobalKey<FormState>();
    var role = user.role;
    var obscure = true;

    try {
      final ok = await showDialog<bool>(
        context: context,
        builder: (ctx) => StatefulBuilder(
          builder: (ctx, setLocal) => AlertDialog(
            title: Text('Edit user', style: GoogleFonts.cinzel(fontWeight: FontWeight.w700)),
            content: SingleChildScrollView(
              child: Form(
                key: formKey,
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    TextFormField(
                      controller: nameCtrl,
                      decoration: const InputDecoration(labelText: 'Name'),
                      validator: (v) => (v == null || v.trim().isEmpty) ? 'Required' : null,
                    ),
                    const SizedBox(height: 10),
                    TextFormField(
                      controller: userCtrl,
                      decoration: const InputDecoration(labelText: 'Username'),
                      validator: (v) => (v == null || v.trim().isEmpty) ? 'Required' : null,
                    ),
                    const SizedBox(height: 10),
                    TextFormField(
                      controller: passCtrl,
                      obscureText: obscure,
                      autofillHints: const [AutofillHints.newPassword],
                      decoration: InputDecoration(
                        labelText: 'New password (optional)',
                        helperText: passCtrl.text.trim().isEmpty
                            ? 'Leave blank to keep the current password'
                            : PasswordHasher.strengthMessage(),
                        helperMaxLines: 2,
                        errorMaxLines: 2,
                        suffixIcon: IconButton(
                          icon: Icon(obscure ? Icons.visibility_off : Icons.visibility),
                          onPressed: () => setLocal(() => obscure = !obscure),
                        ),
                      ),
                      onChanged: (_) => setLocal(() {}),
                      validator: (v) {
                        final t = v?.trim() ?? '';
                        if (t.isEmpty) return null;
                        if (!PasswordHasher.isStrongEnough(t)) {
                          return PasswordHasher.strengthMessage();
                        }
                        return null;
                      },
                    ),
                    const SizedBox(height: 10),
                    TextFormField(
                      controller: contactCtrl,
                      keyboardType: TextInputType.phone,
                      decoration: const InputDecoration(labelText: 'Mobile number'),
                      validator: (v) {
                        if (v == null || v.trim().isEmpty) {
                          return 'Enter mobile number';
                        }
                        return null;
                      },
                    ),
                    const SizedBox(height: 12),
                    DropdownButtonFormField<UserRole>(
                      key: ValueKey(role),
                      initialValue: role,
                      decoration: const InputDecoration(
                        labelText: 'Role',
                        isDense: true,
                        border: OutlineInputBorder(),
                      ),
                      items: [
                        for (final r in UserRole.values)
                          DropdownMenuItem(value: r, child: Text(r.label)),
                      ],
                      onChanged: (v) {
                        if (v == null) return;
                        setLocal(() => role = v);
                      },
                    ),
                    const SizedBox(height: 6),
                    Text(
                      role == UserRole.admin
                          ? 'Full admin — Accounting, Users, and all sections'
                          : role == UserRole.sales
                              ? 'Sales — admin panel without Accounting or Users'
                              : 'User — catalog only, no admin panel',
                      style: TextStyle(
                        fontSize: 11,
                        color: Colors.black.withValues(alpha: 0.55),
                        height: 1.3,
                      ),
                    ),
                  ],
                ),
              ),
            ),
            actions: [
              TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Cancel')),
              ElevatedButton(
                onPressed: () {
                  if (formKey.currentState?.validate() ?? false) {
                    Navigator.pop(ctx, true);
                  }
                },
                child: const Text('Save'),
              ),
            ],
          ),
        ),
      );

      final name = nameCtrl.text.trim();
      final username = userCtrl.text.trim();
      final password = passCtrl.text.trim();
      final contact = contactCtrl.text.trim();

      if (ok != true) return;
      if (!mounted) return;

      showDialog<void>(
        context: context,
        barrierDismissible: false,
        builder: (_) => const Center(
          child: Card(
            child: Padding(
              padding: EdgeInsets.all(24),
              child: CircularProgressIndicator(),
            ),
          ),
        ),
      );

      try {
        await _service.updateUser(
          userId: user.id,
          currentUsername: user.username,
          name: name,
          username: username,
          password: password,
          contact: contact,
          dob: user.dob,
          role: role,
        );
        if (!mounted) return;
        Navigator.of(context).pop(); // loading

        final notes = <String>[];
        if (name != user.name.trim()) notes.add('name updated');
        if (username.toLowerCase() != user.username.trim().toLowerCase()) {
          notes.add('username updated');
        }
        if (contact != user.contact.trim()) notes.add('mobile updated');
        if (role != user.role) notes.add('role → ${role.label}');
        notes.add(password.isEmpty ? 'password not changed' : 'password changed');

        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('User "$username" saved — ${notes.join(', ')}'),
            duration: const Duration(seconds: 4),
          ),
        );
      } catch (e) {
        if (!mounted) return;
        Navigator.of(context).pop(); // loading
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(e.toString().replaceFirst('Exception: ', ''))),
        );
      }
    } finally {
      // Dispose after the dialog route has finished animating out.
      WidgetsBinding.instance.addPostFrameCallback((_) {
        nameCtrl.dispose();
        userCtrl.dispose();
        passCtrl.dispose();
        contactCtrl.dispose();
      });
    }
  }

  Future<void> _addUser() async {
    final nameCtrl = TextEditingController();
    final userCtrl = TextEditingController();
    final passCtrl = TextEditingController();
    final contactCtrl = TextEditingController();
    final formKey = GlobalKey<FormState>();
    var role = UserRole.user;

    try {
      final ok = await showDialog<bool>(
        context: context,
        builder: (ctx) => StatefulBuilder(
          builder: (ctx, setLocal) => AlertDialog(
            title: Text('Add user', style: GoogleFonts.cinzel(fontWeight: FontWeight.w700)),
            content: SingleChildScrollView(
              child: Form(
                key: formKey,
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    TextFormField(
                      controller: nameCtrl,
                      decoration: const InputDecoration(labelText: 'Name'),
                      validator: (v) => (v == null || v.trim().isEmpty) ? 'Required' : null,
                    ),
                    const SizedBox(height: 10),
                    TextFormField(
                      controller: userCtrl,
                      decoration: const InputDecoration(labelText: 'Username'),
                      validator: (v) => (v == null || v.trim().isEmpty) ? 'Required' : null,
                    ),
                    const SizedBox(height: 10),
                    TextFormField(
                      controller: passCtrl,
                      obscureText: true,
                      autofillHints: const [AutofillHints.newPassword],
                      decoration: InputDecoration(
                        labelText: 'Password',
                        helperText: PasswordHasher.strengthMessage(),
                        helperMaxLines: 2,
                      ),
                      validator: (v) {
                        if (v == null || !PasswordHasher.isStrongEnough(v)) {
                          return PasswordHasher.strengthMessage();
                        }
                        return null;
                      },
                    ),
                    const SizedBox(height: 10),
                    TextFormField(
                      controller: contactCtrl,
                      keyboardType: TextInputType.phone,
                      decoration: const InputDecoration(labelText: 'Contact'),
                      validator: (v) {
                        if (v == null || v.trim().isEmpty) {
                          return 'Enter mobile number';
                        }
                        return null;
                      },
                    ),
                    const SizedBox(height: 12),
                    DropdownButtonFormField<UserRole>(
                      key: ValueKey(role),
                      initialValue: role,
                      decoration: const InputDecoration(
                        labelText: 'Role',
                        isDense: true,
                        border: OutlineInputBorder(),
                      ),
                      items: [
                        for (final r in UserRole.values)
                          DropdownMenuItem(value: r, child: Text(r.label)),
                      ],
                      onChanged: (v) {
                        if (v == null) return;
                        setLocal(() => role = v);
                      },
                    ),
                  ],
                ),
              ),
            ),
            actions: [
              TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Cancel')),
              ElevatedButton(
                onPressed: () {
                  if (formKey.currentState?.validate() ?? false) {
                    Navigator.pop(ctx, true);
                  }
                },
                child: const Text('Add'),
              ),
            ],
          ),
        ),
      );

      final name = nameCtrl.text.trim();
      final username = userCtrl.text.trim();
      final password = passCtrl.text.trim();
      final contact = contactCtrl.text.trim();

      if (ok != true) return;
      if (!mounted) return;

      showDialog<void>(
        context: context,
        barrierDismissible: false,
        builder: (_) => const Center(
          child: Card(
            child: Padding(
              padding: EdgeInsets.all(24),
              child: CircularProgressIndicator(),
            ),
          ),
        ),
      );

      try {
        await _service.createUserAsAdmin(
          name: name,
          username: username,
          password: password,
          contact: contact,
          role: role,
        );
        if (!mounted) return;
        Navigator.of(context).pop(); // loading
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('User "$username" added as ${role.label}')),
        );
      } catch (e) {
        if (!mounted) return;
        Navigator.of(context).pop(); // loading
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(e.toString().replaceFirst('Exception: ', ''))),
        );
      }
    } finally {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        nameCtrl.dispose();
        userCtrl.dispose();
        passCtrl.dispose();
        contactCtrl.dispose();
      });
    }
  }

  Future<void> _changeRole(UserModel user) async {
    var next = user.role;
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setLocal) => AlertDialog(
          title: const Text('Change role'),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text('User: ${user.username}'),
              const SizedBox(height: 12),
              for (final r in UserRole.values)
                ListTile(
                  contentPadding: EdgeInsets.zero,
                  title: Text(r.label),
                  subtitle: Text(
                    r == UserRole.admin
                        ? 'Full access'
                        : r == UserRole.sales
                            ? 'No Accounting / Users'
                            : 'Catalog only',
                    style: const TextStyle(fontSize: 12),
                  ),
                  trailing: Icon(
                    next == r ? Icons.check_circle : Icons.circle_outlined,
                    color: next == r ? AppColors.deepGold : Colors.black38,
                  ),
                  onTap: () => setLocal(() => next = r),
                ),
            ],
          ),
          actions: [
            TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Cancel')),
            ElevatedButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('Save')),
          ],
        ),
      ),
    );
    if (ok != true || next == user.role) return;
    await _service.updateUserRole(userId: user.id, role: next);
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text('${user.username} → ${next.label}')),
    );
  }

  Future<void> _deleteUser(UserModel user) async {
    final currentId = context.read<AuthController>().user?.id;
    if (currentId == user.id) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('You cannot delete your own account')),
      );
      return;
    }

    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Delete user?'),
        content: Text('Permanently delete "${user.username}"? This cannot be undone.'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Cancel')),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, true),
            style: FilledButton.styleFrom(backgroundColor: Colors.red.shade700),
            child: const Text('Delete'),
          ),
        ],
      ),
    );
    if (ok != true) return;

    try {
      await _service.deleteUser(user.id);
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('User "${user.username}" deleted')));
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Delete failed: $e')));
    }
  }

  @override
  Widget build(BuildContext context) {
    final canManage = context.watch<AuthController>().canManageUsers;
    if (!canManage) {
      return AdminPageScaffold(
        title: 'Manage users',
        body: Center(
          child: Padding(
            padding: const EdgeInsets.all(24),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(Icons.lock_outline, size: 40, color: AppColors.gold.withValues(alpha: 0.8)),
                const SizedBox(height: 12),
                const Text(
                  'User management is only available to Admin.',
                  textAlign: TextAlign.center,
                  style: TextStyle(fontWeight: FontWeight.w700),
                ),
                const SizedBox(height: 16),
                FilledButton(
                  onPressed: () => Navigator.of(context).maybePop(),
                  style: FilledButton.styleFrom(backgroundColor: AppColors.deepGold),
                  child: const Text('Go back'),
                ),
              ],
            ),
          ),
        ),
      );
    }

    return AdminPageScaffold(
      title: 'Manage users',
      actions: [
        IconButton(
          tooltip: _filtersVisible ? 'Hide filters' : 'Show filters',
          onPressed: () => setState(() => _filtersVisible = !_filtersVisible),
          icon: Badge(
            isLabelVisible: _hasActiveFilters,
            child: Icon(_filtersVisible ? Icons.filter_alt : Icons.filter_alt_outlined),
          ),
        ),
      ],
      floatingActionButton: FloatingActionButton.extended(
        onPressed: _addUser,
        backgroundColor: AppColors.deepGold,
        foregroundColor: Colors.white,
        icon: const Icon(Icons.person_add_alt_1),
        label: const Text('Add user'),
      ),
      body: StreamBuilder<List<UserModel>>(
        stream: _service.watchUsers(),
        builder: (context, snap) {
          if (snap.connectionState == ConnectionState.waiting && !snap.hasData) {
            return const Center(child: CircularProgressIndicator());
          }
          if (snap.hasError) {
            return Center(child: Text('Error: ${snap.error}'));
          }
          final allUsers = snap.data ?? [];
          final users = _filtered(allUsers);

          return Column(
            children: [
              if (_filtersVisible)
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 12, 16, 0),
                  child: Container(
                    padding: const EdgeInsets.all(12),
                    decoration: adminPanelDecoration(),
                    child: Column(
                      children: [
                        TextField(
                          controller: _nameFilterCtrl,
                          decoration: const InputDecoration(
                            labelText: 'Name contains',
                            hintText: '%name%',
                            prefixIcon: Icon(Icons.badge_outlined),
                            isDense: true,
                          ),
                          onChanged: (v) => setState(() => _nameFilter = v),
                        ),
                        const SizedBox(height: 8),
                        TextField(
                          controller: _usernameFilterCtrl,
                          decoration: const InputDecoration(
                            labelText: 'Username (exact match)',
                            prefixIcon: Icon(Icons.person_outline),
                            isDense: true,
                          ),
                          onChanged: (v) => setState(() => _usernameFilter = v),
                        ),
                        const SizedBox(height: 8),
                        TextField(
                          controller: _mobileFilterCtrl,
                          keyboardType: TextInputType.phone,
                          decoration: const InputDecoration(
                            labelText: 'Mobile (exact match)',
                            prefixIcon: Icon(Icons.phone_outlined),
                            isDense: true,
                          ),
                          onChanged: (v) => setState(() => _mobileFilter = v),
                        ),
                        Align(
                          alignment: Alignment.centerRight,
                          child: TextButton(onPressed: _clearFilters, child: const Text('Clear filters')),
                        ),
                      ],
                    ),
                  ),
                ),
              if (_filtersVisible || _hasActiveFilters)
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 8, 16, 0),
                  child: Align(
                    alignment: Alignment.centerLeft,
                    child: Text(
                      '${users.length} of ${allUsers.length} users',
                      style: const TextStyle(fontSize: 12, color: Colors.black54),
                    ),
                  ),
                ),
              Expanded(
                child: allUsers.isEmpty
                    ? const Center(child: Text('No registered users yet.'))
                    : users.isEmpty
                        ? const Center(child: Text('No users match these filters.'))
                        : ListView.separated(
                            padding: const EdgeInsets.fromLTRB(16, 12, 16, 88),
                            itemCount: users.length,
                            separatorBuilder: (_, i) => const SizedBox(height: 10),
                            itemBuilder: (context, index) {
                              final u = users[index];

                              return Container(
                                padding: const EdgeInsets.all(14),
                                decoration: BoxDecoration(
                                  borderRadius: BorderRadius.circular(14),
                                  color: Colors.white,
                                  border: Border.all(color: AppColors.gold.withValues(alpha: 0.5)),
                                  boxShadow: [
                                    BoxShadow(
                                      color: AppColors.gold.withValues(alpha: 0.15),
                                      blurRadius: 8,
                                      offset: const Offset(0, 3),
                                    ),
                                  ],
                                ),
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Row(
                                      children: [
                                        CircleAvatar(
                                          backgroundColor: AppColors.deepGold,
                                          child: Text(
                                            u.username.isNotEmpty ? u.username[0].toUpperCase() : '?',
                                            style: const TextStyle(color: Colors.white),
                                          ),
                                        ),
                                        const SizedBox(width: 12),
                                        Expanded(
                                          child: Column(
                                            crossAxisAlignment: CrossAxisAlignment.start,
                                            children: [
                                              Text(
                                                u.name.isEmpty ? u.username : u.name,
                                                style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 15),
                                              ),
                                              Text(
                                                'Username: ${u.username}',
                                                style: const TextStyle(fontSize: 13, color: Colors.black87),
                                              ),
                                            ],
                                          ),
                                        ),
                                        Container(
                                          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                                          decoration: BoxDecoration(
                                            color: u.role == UserRole.admin
                                                ? AppColors.deepGold
                                                : u.role == UserRole.sales
                                                    ? AppColors.champagne
                                                    : AppColors.softGoldBg,
                                            borderRadius: BorderRadius.circular(20),
                                            border: Border.all(color: AppColors.gold),
                                          ),
                                          child: Text(
                                            u.roleLabel,
                                            style: TextStyle(
                                              fontSize: 11,
                                              fontWeight: FontWeight.w700,
                                              color: u.role == UserRole.admin
                                                  ? Colors.white
                                                  : AppColors.deepGold,
                                            ),
                                          ),
                                        ),
                                      ],
                                    ),
                                    const SizedBox(height: 10),
                                    const Text(
                                      'Password: stored as a secure hash (not viewable)',
                                      style: TextStyle(fontSize: 12, color: Colors.black54),
                                    ),
                                    const SizedBox(height: 4),
                                    Text('Role type: ${u.roleLabel}', style: const TextStyle(fontSize: 13)),
                                    if (u.contact.isNotEmpty)
                                      Text(
                                        'Contact: ${u.contact}',
                                        style: const TextStyle(fontSize: 12, color: Colors.black54),
                                      ),
                                    const SizedBox(height: 10),
                                    Row(
                                      children: [
                                        Expanded(
                                          child: OutlinedButton.icon(
                                            onPressed: () => _editUser(u),
                                            icon: const Icon(Icons.edit_outlined, size: 18),
                                            label: const Text('Edit user'),
                                          ),
                                        ),
                                        const SizedBox(width: 8),
                                        Expanded(
                                          child: OutlinedButton.icon(
                                            onPressed: () => _changeRole(u),
                                            icon: const Icon(
                                              Icons.manage_accounts_outlined,
                                              size: 18,
                                            ),
                                            label: const Text('Change role'),
                                          ),
                                        ),
                                      ],
                                    ),
                                    const SizedBox(height: 8),
                                    SizedBox(
                                      width: double.infinity,
                                      child: OutlinedButton.icon(
                                        onPressed: () => _deleteUser(u),
                                        icon: Icon(Icons.delete_outline, size: 18, color: Colors.red.shade700),
                                        label: Text('Delete user', style: TextStyle(color: Colors.red.shade700)),
                                        style: OutlinedButton.styleFrom(side: BorderSide(color: Colors.red.shade300)),
                                      ),
                                    ),
                                  ],
                                ),
                              );
                            },
                          ),
              ),
            ],
          );
        },
      ),
    );
  }
}
