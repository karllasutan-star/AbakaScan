import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../app/theme.dart';
import '../models/admin_models.dart';
import '../providers/app_providers.dart';

enum _AdminSection { overview, accounts, classifications, analytics }

class AdminScreen extends StatefulWidget {
  const AdminScreen({super.key});

  @override
  State<AdminScreen> createState() => _AdminScreenState();
}

class _AdminScreenState extends State<AdminScreen> {
  _AdminSection _selectedSection = _AdminSection.overview;

  @override
  void initState() {
    super.initState();

    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      _loadAdminData();
    });
  }

  Future<void> _loadAdminData() async {
    final token = context.read<AuthProvider>().token;

    if (token == null || token.trim().isEmpty) {
      return;
    }

    final adminProvider = context.read<AdminProvider>();

    await adminProvider.loadAll(token: token);

    if (!mounted) {
      return;
    }

    if (adminProvider.sessionExpired) {
      await _handleExpiredSession();
    }
  }

  Future<void> _refreshCurrentSection() async {
    final token = context.read<AuthProvider>().token;

    if (token == null || token.trim().isEmpty) {
      return;
    }

    final adminProvider = context.read<AdminProvider>();

    switch (_selectedSection) {
      case _AdminSection.overview:
        await adminProvider.loadOverview(token: token);
        await adminProvider.loadClassifications(token: token);
        break;

      case _AdminSection.accounts:
        await adminProvider.loadUsers(token: token);
        break;

      case _AdminSection.classifications:
      case _AdminSection.analytics:
        await adminProvider.loadClassifications(token: token);
        break;
    }

    if (!mounted) {
      return;
    }

    if (adminProvider.sessionExpired) {
      await _handleExpiredSession();
    }
  }

  Future<void> _refreshAll() async {
    final token = context.read<AuthProvider>().token;

    if (token == null || token.trim().isEmpty) {
      return;
    }

    final adminProvider = context.read<AdminProvider>();

    await adminProvider.refreshAll(token: token);

    if (!mounted) {
      return;
    }

    if (adminProvider.sessionExpired) {
      await _handleExpiredSession();
    }
  }

  Future<void> _handleExpiredSession() async {
    context.read<AdminProvider>().reset();
    context.read<HistoryProvider>().reset();
    context.read<ClassificationProvider>().reset();
    context.read<ImageSelectionProvider>().removeImage();

    await context.read<AuthProvider>().expireSession();

    if (!mounted) {
      return;
    }

    Navigator.of(context).popUntil((route) => route.isFirst);
  }

  Future<void> _logout() async {
    context.read<AdminProvider>().reset();
    context.read<HistoryProvider>().reset();
    context.read<ClassificationProvider>().reset();
    context.read<ImageSelectionProvider>().removeImage();

    await context.read<AuthProvider>().logout();

    if (!mounted) {
      return;
    }

    Navigator.of(context).popUntil((route) => route.isFirst);
  }

  void _selectSection(_AdminSection section) {
    if (_selectedSection == section) {
      return;
    }

    // Startup loads all sections. Switching tabs uses those results;
    // the existing Refresh and Retry controls still request fresh data.
    setState(() {
      _selectedSection = section;
    });
  }

  Future<void> _openCreateAdmin() async {
    final created = await showDialog<bool>(
      context: context,
      barrierDismissible: false,
      builder: (_) => const _CreateAdminDialog(),
    );

    if (!mounted) {
      return;
    }

    final adminProvider = context.read<AdminProvider>();

    if (adminProvider.sessionExpired) {
      await _handleExpiredSession();
      return;
    }

    if (created != true) {
      return;
    }

    final token = context.read<AuthProvider>().token;

    if (token != null && token.trim().isNotEmpty) {
      await Future.wait([
        adminProvider.loadOverview(token: token),
        adminProvider.loadUsers(token: token),
      ]);
    }

    if (!mounted) {
      return;
    }

    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(
        const SnackBar(
          content: Text('Administrator account created successfully.'),
        ),
      );
  }

  @override
  Widget build(BuildContext context) {
    final authProvider = context.watch<AuthProvider>();

    final rawName = authProvider.currentUser?.fullName;

    final adminName = rawName != null && rawName.trim().isNotEmpty
        ? rawName.trim()
        : 'Administrator';

    final theme = Theme.of(context);
    final backgroundColor = theme.scaffoldBackgroundColor;

    return LayoutBuilder(
      builder: (context, constraints) {
        final desktop = constraints.maxWidth >= AppBreakpoints.desktop;

        if (desktop) {
          return Scaffold(
            backgroundColor: backgroundColor,
            body: Row(
              children: [
                SizedBox(
                  width: 214,
                  child: _AdminSidebar(
                    selectedSection: _selectedSection,
                    onSectionSelected: _selectSection,
                    onLogout: _logout,
                  ),
                ),
                Expanded(
                  child: _AdminBody(
                    adminName: adminName,
                    selectedSection: _selectedSection,
                    onRefreshCurrent: _refreshCurrentSection,
                    onRefreshAll: _refreshAll,
                    onCreateAdmin: _openCreateAdmin,
                  ),
                ),
              ],
            ),
          );
        }

        return Scaffold(
          backgroundColor: backgroundColor,
          appBar: AppBar(
            backgroundColor: backgroundColor,
            surfaceTintColor: Colors.transparent,
            elevation: 0,
            automaticallyImplyLeading: false,
            titleSpacing: 0,
            toolbarHeight: 56,
            title: LayoutBuilder(
              builder: (toolbarContext, constraints) {
                if (constraints.maxWidth < 96) {
                  return const SizedBox.shrink();
                }
                return Row(
                  children: [
                    SizedBox(
                      width: 48,
                      child: IconButton(
                        tooltip: 'Open navigation menu',
                        onPressed: () =>
                            Scaffold.of(toolbarContext).openDrawer(),
                        icon: const Icon(Icons.menu_rounded),
                      ),
                    ),
                    const Expanded(
                      child: Align(
                        alignment: Alignment.centerLeft,
                        child: FittedBox(
                          fit: BoxFit.scaleDown,
                          child: _Brand(darkText: true),
                        ),
                      ),
                    ),
                    SizedBox(
                      width: 48,
                      child: IconButton(
                        tooltip: 'Refresh',
                        onPressed: _refreshCurrentSection,
                        icon: const Icon(Icons.refresh_rounded),
                      ),
                    ),
                  ],
                );
              },
            ),
          ),
          drawer: _AdminDrawer(
            selectedSection: _selectedSection,
            onSectionSelected: _selectSection,
            onLogout: _logout,
          ),
          body: _AdminBody(
            adminName: adminName,
            selectedSection: _selectedSection,
            onRefreshCurrent: _refreshCurrentSection,
            onRefreshAll: _refreshAll,
            onCreateAdmin: _openCreateAdmin,
            compact: true,
          ),
        );
      },
    );
  }
}

// ============================================================
// BODY
// ============================================================

class _AdminBody extends StatelessWidget {
  const _AdminBody({
    required this.adminName,
    required this.selectedSection,
    required this.onRefreshCurrent,
    required this.onRefreshAll,
    required this.onCreateAdmin,
    this.compact = false,
  });

  final String adminName;
  final _AdminSection selectedSection;

  final Future<void> Function() onRefreshCurrent;
  final Future<void> Function() onRefreshAll;
  final Future<void> Function() onCreateAdmin;

  final bool compact;

  @override
  Widget build(BuildContext context) {
    return RefreshIndicator(
      onRefresh: onRefreshCurrent,
      child: CustomScrollView(
        key: PageStorageKey('admin-${selectedSection.name}'),
        physics: const AlwaysScrollableScrollPhysics(),
        slivers: [
          SliverLayoutBuilder(
            builder: (context, constraints) {
              final basePadding = compact ? 16.0 : 28.0;
              final available = constraints.crossAxisExtent - basePadding * 2;
              final extra = available > 1220 ? (available - 1220) / 2 : 0.0;
              return SliverPadding(
                padding: EdgeInsets.fromLTRB(
                  basePadding + extra,
                  compact ? 14 : 26,
                  basePadding + extra,
                  40,
                ),
                sliver: SliverMainAxisGroup(
                  slivers: [
                    SliverToBoxAdapter(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          _AdminHeader(
                            adminName: adminName,
                            selectedSection: selectedSection,
                            onRefresh: onRefreshCurrent,
                            compact: compact,
                          ),
                          const SizedBox(height: 20),
                        ],
                      ),
                    ),
                    switch (selectedSection) {
                      _AdminSection.overview => SliverToBoxAdapter(
                        child: _OverviewSection(
                          onRefresh: onRefreshAll,
                          onCreateAdmin: onCreateAdmin,
                        ),
                      ),
                      _AdminSection.accounts => _AccountsSection(
                        onRefresh: onRefreshCurrent,
                        onCreateAdmin: onCreateAdmin,
                      ),
                      _AdminSection.classifications => _ClassificationsSection(
                        onRefresh: onRefreshCurrent,
                      ),
                      _AdminSection.analytics => SliverToBoxAdapter(
                        child: _AnalyticsSection(onRefresh: onRefreshCurrent),
                      ),
                    },
                    const SliverToBoxAdapter(
                      child: Column(
                        children: [SizedBox(height: 20), _AdminAccessNotice()],
                      ),
                    ),
                  ],
                ),
              );
            },
          ),
        ],
      ),
    );
  }
}

// ============================================================
// HEADER
// ============================================================

class _AdminHeader extends StatelessWidget {
  const _AdminHeader({
    required this.adminName,
    required this.selectedSection,
    required this.onRefresh,
    required this.compact,
  });

  final String adminName;
  final _AdminSection selectedSection;
  final Future<void> Function() onRefresh;
  final bool compact;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;

    final title = switch (selectedSection) {
      _AdminSection.overview => 'Administrator Dashboard',
      _AdminSection.accounts => 'Account Management',
      _AdminSection.classifications => 'Classification Records',
      _AdminSection.analytics => 'Classification Analytics',
    };

    final description = switch (selectedSection) {
      _AdminSection.overview =>
        'Monitor account and classification activity across ABAKASCAN.',
      _AdminSection.accounts => 'Review registered accounts and create authorized administrator accounts.',
      _AdminSection.classifications =>
        'Review classification records created across user accounts.',
      _AdminSection.analytics =>
        'Review saved classification activity across user accounts.',
    };

    final heading = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          'ADMINISTRATION',
          style: AppTypography.label.copyWith(
            color: colors.primary,
            fontSize: 10,
            fontWeight: FontWeight.w700,
            letterSpacing: 2,
          ),
        ),

        const SizedBox(height: 8),

        Text(
          title,
          style: AppTypography.pageTitle.copyWith(
            color: colors.onSurface,
            fontSize: compact ? 27 : 34,
          ),
        ),

        const SizedBox(height: 7),

        Text(
          'Signed in as $adminName',
          style: AppTypography.body.copyWith(
            color: colors.onSurface,
            fontWeight: FontWeight.w600,
          ),
        ),

        const SizedBox(height: 5),

        ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 720),
          child: Text(
            description,
            style: AppTypography.bodySecondary.copyWith(
              color: colors.onSurfaceVariant,
              height: 1.5,
            ),
          ),
        ),
      ],
    );

    if (compact) {
      return heading;
    }

    return Row(
      crossAxisAlignment: CrossAxisAlignment.end,
      children: [
        Expanded(child: heading),
        const SizedBox(width: 20),
        OutlinedButton.icon(
          onPressed: onRefresh,
          icon: const Icon(Icons.refresh_rounded),
          label: const Text('Refresh'),
        ),
      ],
    );
  }
}

// ============================================================
// OVERVIEW
// ============================================================

class _OverviewSection extends StatelessWidget {
  const _OverviewSection({
    required this.onRefresh,
    required this.onCreateAdmin,
  });

  final Future<void> Function() onRefresh;
  final Future<void> Function() onCreateAdmin;

  @override
  Widget build(BuildContext context) {
    final admin = context.watch<AdminProvider>();

    if (admin.overviewLoading && admin.overview == null) {
      return const _AdminLoadingState(
        message: 'Loading administrator dashboard...',
      );
    }

    if (admin.overviewError != null && admin.overview == null) {
      return _AdminErrorState(
        title: 'Unable to load administrator dashboard',
        message: admin.overviewError!,
        onRetry: onRefresh,
      );
    }

    final overview = admin.overview;

    if (overview == null) {
      return _AdminErrorState(
        title: 'Dashboard unavailable',
        message: 'Administrator statistics are not available yet.',
        onRetry: onRefresh,
      );
    }

    final latest = admin.latestClassification;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _AdminHero(
          totalAccounts: overview.totalUsers,
          totalClassifications: overview.totalClassifications,
          onCreateAdmin: onCreateAdmin,
        ),

        const SizedBox(height: 18),

        _OverviewCards(
          totalUsers: overview.totalUsers,
          regularUsers: overview.totalRegularUsers,
          admins: overview.totalAdmins,
          classifications: overview.totalClassifications,
        ),

        const SizedBox(height: 18),

        _SectionCard(
          title: 'Latest Classification',
          subtitle: 'Most recent system-wide classification activity.',
          trailing: admin.classificationsLoading
              ? const SizedBox(
                  width: 18,
                  height: 18,
                  child: CircularProgressIndicator(strokeWidth: 2),
                )
              : null,
          child: latest == null
              ? const _MiniEmptyState(
                  icon: Icons.analytics_outlined,
                  title: 'No classification records yet',
                  description: 'Classification activity will appear here when users begin analyzing images.',
                )
              : _LatestClassification(record: latest),
        ),
      ],
    );
  }
}

class _AdminHero extends StatelessWidget {
  const _AdminHero({
    required this.totalAccounts,
    required this.totalClassifications,
    required this.onCreateAdmin,
  });

  final int totalAccounts;
  final int totalClassifications;
  final Future<void> Function() onCreateAdmin;

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) {
        final textScale = MediaQuery.textScalerOf(context).scale(14) / 14;
        final narrow = constraints.maxWidth < 704 || textScale > 1.3;

        final content = Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const FittedBox(
              fit: BoxFit.scaleDown,
              alignment: Alignment.centerLeft,
              child: _Brand(),
            ),
            const SizedBox(height: 26),
            Text(
              'System intelligence\nat a glance.',
              style: AppTypography.pageTitle.copyWith(
                color: Colors.white,
                fontSize: narrow ? 26 : 31,
                height: 1.04,
              ),
            ),
            const SizedBox(height: 9),
            Text(
              '$totalAccounts accounts \u2022 '
              '$totalClassifications classifications',
              style: AppTypography.bodySecondary.copyWith(
                color: Colors.white.withValues(alpha: 0.75),
              ),
            ),
          ],
        );

        final action = FilledButton.icon(
          style: FilledButton.styleFrom(
            backgroundColor: AppColors.fiberBeige,
            foregroundColor: AppColors.primaryDark,
            padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 16),
          ),
          onPressed: onCreateAdmin,
          icon: const Icon(Icons.person_add_alt_1_outlined),
          label: const Text(
            'Create Administrator',
            textAlign: TextAlign.center,
          ),
        );

        return ClipRRect(
          borderRadius: BorderRadius.circular(18),
          child: Stack(
            children: [
              Positioned.fill(
                child: Image.asset(
                  'assets/images/abakascan_auth_hero.png',
                  fit: BoxFit.cover,
                ),
              ),
              const Positioned.fill(
                child: DecoratedBox(
                  decoration: BoxDecoration(
                    gradient: LinearGradient(
                      begin: Alignment.centerLeft,
                      end: Alignment.centerRight,
                      colors: [
                        Color(0xF60F3D2E),
                        Color(0xDC0F3D2E),
                        Color(0x700F3D2E),
                        Color(0x220F3D2E),
                      ],
                    ),
                  ),
                ),
              ),
              const Positioned.fill(
                child: IgnorePointer(
                  child: CustomPaint(painter: _FiberLinePainter()),
                ),
              ),
              ConstrainedBox(
                constraints: const BoxConstraints(minHeight: 230),
                child: SizedBox(
                  width: double.infinity,
                  child: Padding(
                    padding: const EdgeInsets.all(22),
                    child: narrow
                        ? Column(
                            mainAxisSize: MainAxisSize.min,
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              content,
                              const SizedBox(height: 24),
                              SizedBox(width: double.infinity, child: action),
                            ],
                          )
                        : Row(
                            children: [
                              Expanded(child: content),
                              const SizedBox(width: 24),
                              action,
                            ],
                          ),
                  ),
                ),
              ),
            ],
          ),
        );
      },
    );
  }
}

class _OverviewCards extends StatelessWidget {
  const _OverviewCards({
    required this.totalUsers,
    required this.regularUsers,
    required this.admins,
    required this.classifications,
  });

  final int totalUsers;
  final int regularUsers;
  final int admins;
  final int classifications;

  @override
  Widget build(BuildContext context) {
    final cards = [
      _MetricData(
        icon: Icons.people_outline,
        label: 'Total Accounts',
        value: totalUsers.toString(),
      ),
      _MetricData(
        icon: Icons.person_outline,
        label: 'Regular Users',
        value: regularUsers.toString(),
      ),
      _MetricData(
        icon: Icons.admin_panel_settings_outlined,
        label: 'Administrators',
        value: admins.toString(),
      ),
      _MetricData(
        icon: Icons.analytics_outlined,
        label: 'Classifications',
        value: classifications.toString(),
      ),
    ];

    return LayoutBuilder(
      builder: (context, constraints) {
        final columns = constraints.maxWidth < 320
            ? 1
            : constraints.maxWidth < 650
            ? 2
            : 4;
        final width = (constraints.maxWidth - 12 * (columns - 1)) / columns;
        return Wrap(
          spacing: 12,
          runSpacing: 12,
          children: [
            for (final card in cards)
              SizedBox(
                width: width,
                child: _MetricCard(data: card),
              ),
          ],
        );
      },
    );
  }
}

class _MetricData {
  const _MetricData({
    required this.icon,
    required this.label,
    required this.value,
  });

  final IconData icon;
  final String label;
  final String value;
}

class _MetricCard extends StatelessWidget {
  const _MetricCard({required this.data});

  final _MetricData data;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;

    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: colors.surface,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: colors.outlineVariant),
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            width: 39,
            height: 39,
            decoration: BoxDecoration(
              color: colors.primaryContainer,
              shape: BoxShape.circle,
            ),
            child: Icon(data.icon, color: colors.primary, size: 19),
          ),

          const SizedBox(height: 18),

          Text(
            data.value,
            style: AppTypography.sectionTitle.copyWith(
              color: colors.onSurface,
              fontSize: 22,
            ),
          ),

          const SizedBox(height: 3),

          Text(
            data.label,
            style: AppTypography.caption.copyWith(
              color: colors.onSurfaceVariant,
            ),
          ),
        ],
      ),
    );
  }
}

// ============================================================
// ANALYTICS
// ============================================================

class _AnalyticsSection extends StatelessWidget {
  const _AnalyticsSection({required this.onRefresh});

  final Future<void> Function() onRefresh;

  @override
  Widget build(BuildContext context) {
    final admin = context.watch<AdminProvider>();
    final records = admin.classificationRecords;
    final colors = Theme.of(context).colorScheme;

    if (admin.classificationsLoading && records.isEmpty) {
      return const _AdminLoadingState(
        message: 'Loading classification analytics...',
      );
    }
    if (admin.classificationsError != null && records.isEmpty) {
      return _AdminErrorState(
        title: 'Unable to load analytics',
        message: admin.classificationsError!,
        onRetry: onRefresh,
      );
    }
    if (records.isEmpty) {
      return const _AdminEmptyState(
        icon: Icons.insights_outlined,
        title: 'No classification analytics yet',
        description: 'Analytics will appear when users save classifications.',
      );
    }

    // All figures use the records returned by the existing admin endpoint.
    // These scores do not measure grading accuracy.
    final counts = <String, int>{'JK': 0, 'S-I': 0, 'S-S2': 0};
    final scores = <double>[];
    final now = DateTime.now();
    var thisMonth = 0;
    for (final record in records) {
      final label = record.predictedGrade.trim();
      final grade = label.isEmpty ? 'Unspecified' : label;
      counts[grade] = (counts[grade] ?? 0) + 1;
      final score = record.confidence;
      if (score.isFinite && score >= 0 && score <= 1) scores.add(score);
      final date = record.createdAt.toLocal();
      if (date.year == now.year && date.month == now.month) thisMonth++;
    }
    final average = scores.isEmpty
        ? null
        : scores.reduce((sum, value) => sum + value) / scores.length;
    final maximumCount = counts.values.reduce((a, b) => a > b ? a : b);
    final commonGrades = counts.entries
        .where((entry) => entry.value == maximumCount)
        .map((entry) => entry.key)
        .toList();
    final commonGrade = commonGrades.length == 1 ? commonGrades.first : 'Tie';
    final orderedGrades = [
      'JK',
      'S-I',
      'S-S2',
      ...(counts.keys
          .where((grade) => grade != 'JK' && grade != 'S-I' && grade != 'S-S2')
          .toList()
        ..sort()),
    ];
    final metrics = [
      _MetricData(
        icon: Icons.analytics_outlined,
        label: 'Saved Analyses',
        value: records.length.toString(),
      ),
      _MetricData(
        icon: Icons.insights_outlined,
        label: 'Average Model Score',
        value: average == null ? '—' : '${(average * 100).toStringAsFixed(1)}%',
      ),
      _MetricData(
        icon: Icons.workspace_premium_outlined,
        label: 'Most Common Grade',
        value: commonGrade,
      ),
      _MetricData(
        icon: Icons.calendar_today_outlined,
        label: 'Saved This Month',
        value: thisMonth.toString(),
      ),
    ];
    final highest = scores.isEmpty
        ? null
        : scores.reduce((a, b) => a > b ? a : b);
    final lowest = scores.isEmpty
        ? null
        : scores.reduce((a, b) => a < b ? a : b);
    String formatScore(double? value) =>
        value == null ? '—' : '${(value * 100).toStringAsFixed(1)}%';

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (admin.classificationsError != null) ...[
          _AdminInlineError(
            message: admin.classificationsError!,
            onClose: () =>
                context.read<AdminProvider>().clearClassificationsError(),
          ),
          const SizedBox(height: 16),
        ],
        if (admin.classificationsLoading)
          const Padding(
            padding: EdgeInsets.only(bottom: 16),
            child: LinearProgressIndicator(),
          ),
        LayoutBuilder(
          builder: (context, constraints) {
            final columns = constraints.maxWidth < 320
                ? 1
                : constraints.maxWidth < 780
                ? 2
                : 4;
            final width = (constraints.maxWidth - 12 * (columns - 1)) / columns;
            return Wrap(
              spacing: 12,
              runSpacing: 12,
              children: [
                for (final metric in metrics)
                  SizedBox(
                    width: width,
                    child: _MetricCard(data: metric),
                  ),
              ],
            );
          },
        ),
        const SizedBox(height: 18),
        _SectionCard(
          title: 'Grade Distribution',
          subtitle: 'Counts of saved classifications in the loaded records.',
          child: Column(
            children: [
              for (var index = 0; index < orderedGrades.length; index++)
                Padding(
                  padding: EdgeInsets.only(
                    bottom: index == orderedGrades.length - 1 ? 0 : 18,
                  ),
                  child: Column(
                    children: [
                      Row(
                        children: [
                          Expanded(
                            child: Text(
                              orderedGrades[index],
                              style: AppTypography.body.copyWith(
                                color: colors.onSurface,
                              ),
                            ),
                          ),
                          Text(
                            '${counts[orderedGrades[index]]}  •  '
                            '${(counts[orderedGrades[index]]! / records.length * 100).toStringAsFixed(1)}%',
                            style: AppTypography.caption.copyWith(
                              color: colors.onSurfaceVariant,
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 8),
                      ClipRRect(
                        borderRadius: BorderRadius.circular(999),
                        child: LinearProgressIndicator(
                          value: counts[orderedGrades[index]]! / records.length,
                          minHeight: 8,
                          backgroundColor: colors.surfaceContainerHighest,
                          valueColor: AlwaysStoppedAnimation<Color>(
                            colors.primary,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
            ],
          ),
        ),
        const SizedBox(height: 18),
        _SectionCard(
          title: 'Model Score Summary',
          subtitle: 'Top grade scores stored with saved analyses.',
          child: Column(
            children: [
              for (final entry in <String, String>{
                'Highest Model Score': formatScore(highest),
                'Average Model Score': formatScore(average),
                'Lowest Model Score': formatScore(lowest),
              }.entries)
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: 8),
                  child: Row(
                    children: [
                      Expanded(
                        child: Text(
                          entry.key,
                          style: AppTypography.body.copyWith(
                            color: colors.onSurface,
                          ),
                        ),
                      ),
                      const SizedBox(width: 12),
                      Text(
                        entry.value,
                        style: AppTypography.cardTitle.copyWith(
                          color: colors.onSurface,
                        ),
                      ),
                    ],
                  ),
                ),
            ],
          ),
        ),
        const SizedBox(height: 14),
      ],
    );
  }
}

// ============================================================
// ACCOUNTS
// ============================================================

class _AccountsSection extends StatelessWidget {
  const _AccountsSection({
    required this.onRefresh,
    required this.onCreateAdmin,
  });

  final Future<void> Function() onRefresh;
  final Future<void> Function() onCreateAdmin;

  @override
  Widget build(BuildContext context) {
    final admin = context.watch<AdminProvider>();
    final users = admin.users;

    final header = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _SectionHeading(
          title: 'Registered Accounts',
          description: 'Review ABAKASCAN user and administrator accounts.',
          button: FilledButton.icon(
            style: FilledButton.styleFrom(
              backgroundColor: AppColors.primaryDark,
              foregroundColor: Colors.white,
            ),
            onPressed: onCreateAdmin,
            icon: const Icon(Icons.person_add_alt_1_outlined),
            label: const Text('Create Administrator'),
          ),
        ),

        const SizedBox(height: 16),

        if (admin.usersLoading && users.isEmpty)
          const _AdminLoadingState(message: 'Loading accounts...')
        else if (admin.usersError != null && users.isEmpty)
          _AdminErrorState(
            title: 'Unable to load accounts',
            message: admin.usersError!,
            onRetry: onRefresh,
          )
        else if (users.isEmpty)
          const _AdminEmptyState(
            icon: Icons.people_outline,
            title: 'No accounts available',
            description: 'Registered accounts will appear here.',
          )
        else ...[
          if (admin.usersError != null) ...[
            _AdminInlineError(
              message: admin.usersError!,
              onClose: () {
                context.read<AdminProvider>().clearUsersError();
              },
            ),
            const SizedBox(height: 12),
          ],
        ],
      ],
    );
    return SliverMainAxisGroup(
      slivers: [
        SliverToBoxAdapter(child: header),
        if (users.isNotEmpty) _AccountsList(users: users),
      ],
    );
  }
}

class _AccountsList extends StatelessWidget {
  const _AccountsList({required this.users});

  final List<AdminUserModel> users;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;

    return SliverLayoutBuilder(
      builder: (context, constraints) {
        if (constraints.crossAxisExtent < 800) {
          return SliverList(
            delegate: SliverChildBuilderDelegate(
              (context, index) => Padding(
                padding: EdgeInsets.only(
                  bottom: index == users.length - 1 ? 0 : 10,
                ),
                child: _AccountCard(user: users[index]),
              ),
              childCount: users.length,
            ),
          );
        }

        return SliverToBoxAdapter(
          child: Container(
            width: double.infinity,
            decoration: BoxDecoration(
              color: colors.surface,
              borderRadius: BorderRadius.circular(15),
              border: Border.all(color: colors.outlineVariant),
            ),
            clipBehavior: Clip.antiAlias,
            child: SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              child: DataTable(
                headingRowColor: WidgetStatePropertyAll(
                  colors.surfaceContainerHighest,
                ),
                columns: const [
                  DataColumn(label: Text('NAME')),
                  DataColumn(label: Text('EMAIL')),
                  DataColumn(label: Text('ACCOUNT ROLE')),
                  DataColumn(label: Text('STAKEHOLDER ROLE')),
                  DataColumn(label: Text('CREATED')),
                ],
                rows: users.map((user) {
                  return DataRow(
                    cells: [
                      DataCell(
                        Text(
                          user.fullName.trim().isEmpty ? '—' : user.fullName,
                        ),
                      ),
                      DataCell(
                        Text(user.email.trim().isEmpty ? '—' : user.email),
                      ),
                      DataCell(
                        _RoleBadge(
                          role: user.accountRoleLabel,
                          admin: user.isAdmin,
                        ),
                      ),
                      DataCell(Text(user.stakeholderDisplayName ?? '—')),
                      DataCell(
                        Text(
                          user.createdAt == null
                              ? '—'
                              : _formatDate(user.createdAt!),
                        ),
                      ),
                    ],
                  );
                }).toList(),
              ),
            ),
          ),
        );
      },
    );
  }
}

class _AccountCard extends StatelessWidget {
  const _AccountCard({required this.user});

  final AdminUserModel user;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final displayName = user.fullName.trim().isEmpty
        ? 'Unnamed account'
        : user.fullName;

    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: colors.surface,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: colors.outlineVariant),
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Container(
                width: 46,
                height: 46,
                decoration: BoxDecoration(
                  color: colors.primaryContainer,
                  shape: BoxShape.circle,
                ),
                child: Icon(
                  user.isAdmin
                      ? Icons.admin_panel_settings_outlined
                      : Icons.person_outline,
                  color: colors.primary,
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      displayName,
                      style: AppTypography.cardTitle.copyWith(
                        color: colors.onSurface,
                      ),
                    ),
                    const SizedBox(height: 6),
                    _RoleBadge(
                      role: user.accountRoleLabel,
                      admin: user.isAdmin,
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          Text(
            user.email.trim().isEmpty ? 'No email available' : user.email,
            style: AppTypography.caption.copyWith(
              color: colors.onSurfaceVariant,
            ),
          ),
          const SizedBox(height: 15),
          const Divider(),
          const SizedBox(height: 10),
          _AccountDetail(
            label: 'Stakeholder Role',
            value: user.stakeholderDisplayName ?? 'Not applicable',
          ),
          const SizedBox(height: 14),
          _AccountDetail(
            label: 'Created',
            value: user.createdAt == null
                ? '—'
                : _formatDateTime(user.createdAt!),
          ),
        ],
      ),
    );
  }
}

class _RoleBadge extends StatelessWidget {
  const _RoleBadge({required this.role, required this.admin});

  final String role;
  final bool admin;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 5),
      decoration: BoxDecoration(
        color: admin ? colors.primaryContainer : colors.surfaceContainerHighest,
        borderRadius: BorderRadius.circular(999),
      ),
      child: Text(
        role.toUpperCase(),
        style: AppTypography.caption.copyWith(
          color: admin ? colors.onPrimaryContainer : colors.onSurfaceVariant,
          fontSize: 8,
          fontWeight: FontWeight.w700,
        ),
      ),
    );
  }
}

class _AccountDetail extends StatelessWidget {
  const _AccountDetail({required this.label, required this.value});

  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;

    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          label,
          style: AppTypography.caption.copyWith(color: colors.onSurfaceVariant),
        ),
        const SizedBox(height: 4),
        Text(
          value,
          style: AppTypography.body.copyWith(color: colors.onSurface),
        ),
      ],
    );
  }
}

// ============================================================
// CLASSIFICATIONS
// ============================================================

class _ClassificationsSection extends StatelessWidget {
  const _ClassificationsSection({required this.onRefresh});

  final Future<void> Function() onRefresh;

  @override
  Widget build(BuildContext context) {
    final admin = context.watch<AdminProvider>();
    final records = admin.classificationRecords;

    final header = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const _SectionHeading(
          title: 'System Classifications',
          description:
              'Review classification records created by ABAKASCAN users.',
        ),

        const SizedBox(height: 16),

        if (admin.classificationsLoading && records.isEmpty)
          const _AdminLoadingState(message: 'Loading classification records...')
        else if (admin.classificationsError != null && records.isEmpty)
          _AdminErrorState(
            title: 'Unable to load classifications',
            message: admin.classificationsError!,
            onRetry: onRefresh,
          )
        else if (records.isEmpty)
          const _AdminEmptyState(
            icon: Icons.analytics_outlined,
            title: 'No classification records yet',
            description: 'Classification records will appear here after users save analyses.',
          )
        else ...[
          if (admin.classificationsError != null) ...[
            _AdminInlineError(
              message: admin.classificationsError!,
              onClose: () {
                context.read<AdminProvider>().clearClassificationsError();
              },
            ),
            const SizedBox(height: 12),
          ],
        ],
      ],
    );
    return SliverMainAxisGroup(
      slivers: [
        SliverToBoxAdapter(child: header),
        if (records.isNotEmpty) _ClassificationList(records: records),
      ],
    );
  }
}

class _ClassificationList extends StatelessWidget {
  const _ClassificationList({required this.records});

  final List<AdminClassificationRecordModel> records;

  @override
  Widget build(BuildContext context) {
    final sorted = [...records]
      ..sort((a, b) => b.createdAt.compareTo(a.createdAt));

    return SliverList(
      delegate: SliverChildBuilderDelegate(
        (context, index) => Padding(
          padding: EdgeInsets.only(bottom: index == sorted.length - 1 ? 0 : 10),
          child: _ClassificationCard(record: sorted[index]),
        ),
        childCount: sorted.length,
      ),
    );
  }
}

class _ClassificationCard extends StatelessWidget {
  const _ClassificationCard({required this.record});

  final AdminClassificationRecordModel record;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;

    final confidence = _confidence(record.confidencePercentage);

    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: colors.surface,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: colors.outlineVariant),
      ),
      child: LayoutBuilder(
        builder: (context, constraints) {
          final compact = constraints.maxWidth < 720;

          final information = Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Container(
                width: 50,
                height: 50,
                decoration: BoxDecoration(
                  color: colors.primaryContainer,
                  shape: BoxShape.circle,
                ),
                child: Icon(Icons.analytics_outlined, color: colors.primary),
              ),

              const SizedBox(width: 13),

              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Analysis ${_shortId(record.id)}',
                      style: AppTypography.cardTitle.copyWith(
                        color: colors.onSurface,
                      ),
                    ),

                    const SizedBox(height: 5),

                    Wrap(
                      spacing: 14,
                      runSpacing: 7,
                      children: [
                        _MetaItem(
                          icon: Icons.person_outline,
                          text: record.ownerDisplayName,
                        ),
                        _MetaItem(
                          icon: Icons.calendar_today_outlined,
                          text: _formatDateTime(record.createdAt),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ],
          );

          final result = Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              _GradeBadge(grade: record.predictedGrade),

              const SizedBox(width: 12),

              Column(
                crossAxisAlignment: CrossAxisAlignment.end,
                children: [
                  Text(
                    '${confidence.toStringAsFixed(1)}%',
                    style: AppTypography.cardTitle.copyWith(
                      color: colors.onSurface,
                    ),
                  ),
                  Text(
                    'Confidence',
                    style: AppTypography.caption.copyWith(
                      color: colors.onSurfaceVariant,
                    ),
                  ),
                ],
              ),

              const SizedBox(width: 10),

              IconButton(
                tooltip: 'Details',
                onPressed: () {
                  _showClassificationDetails(context, record);
                },
                icon: const Icon(Icons.chevron_right_rounded),
              ),
            ],
          );

          if (compact) {
            return Column(
              children: [
                information,
                const SizedBox(height: 15),
                const Divider(),
                const SizedBox(height: 10),
                Row(
                  mainAxisAlignment: MainAxisAlignment.end,
                  children: [result],
                ),
              ],
            );
          }

          return Row(
            children: [
              Expanded(child: information),
              const SizedBox(width: 20),
              result,
            ],
          );
        },
      ),
    );
  }
}

class _LatestClassification extends StatelessWidget {
  const _LatestClassification({required this.record});

  final AdminClassificationRecordModel record;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;

    final confidence = _confidence(record.confidencePercentage);

    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: colors.primaryContainer,
        borderRadius: BorderRadius.circular(13),
      ),
      child: LayoutBuilder(
        builder: (context, constraints) {
          final compact = constraints.maxWidth < 620;

          final identity = Row(
            children: [
              Container(
                width: 48,
                height: 48,
                decoration: BoxDecoration(
                  color: colors.surface,
                  shape: BoxShape.circle,
                ),
                child: Icon(
                  Icons.document_scanner_outlined,
                  color: colors.primary,
                ),
              ),

              const SizedBox(width: 12),

              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      record.predictedGrade,
                      style: AppTypography.sectionTitle.copyWith(
                        color: colors.onPrimaryContainer,
                        fontSize: 20,
                      ),
                    ),

                    const SizedBox(height: 3),

                    Text(
                      record.ownerDisplayName,
                      style: AppTypography.caption.copyWith(
                        color: colors.onPrimaryContainer.withValues(
                          alpha: 0.72,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ],
          );

          final details = Column(
            crossAxisAlignment: compact
                ? CrossAxisAlignment.start
                : CrossAxisAlignment.end,
            children: [
              Text(
                '${confidence.toStringAsFixed(1)}% confidence',
                style: AppTypography.cardTitle.copyWith(
                  color: colors.onPrimaryContainer,
                  fontSize: 13,
                ),
              ),

              const SizedBox(height: 4),

              Text(
                _formatDateTime(record.createdAt),
                style: AppTypography.caption.copyWith(
                  color: colors.onPrimaryContainer.withValues(alpha: 0.72),
                ),
              ),
            ],
          );

          if (compact) {
            return Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [identity, const SizedBox(height: 12), details],
            );
          }

          return Row(
            children: [
              Expanded(child: identity),
              details,
            ],
          );
        },
      ),
    );
  }
}

// ============================================================
// GENERIC SECTION COMPONENTS
// ============================================================

class _SectionHeading extends StatelessWidget {
  const _SectionHeading({
    required this.title,
    required this.description,
    this.button,
  });

  final String title;
  final String description;
  final Widget? button;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;

    return LayoutBuilder(
      builder: (context, constraints) {
        final compact = constraints.maxWidth < 650;

        final heading = Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              title,
              style: AppTypography.sectionTitle.copyWith(
                color: colors.onSurface,
                fontSize: 20,
              ),
            ),

            const SizedBox(height: 5),

            Text(
              description,
              style: AppTypography.bodySecondary.copyWith(
                color: colors.onSurfaceVariant,
              ),
            ),
          ],
        );

        if (button == null) {
          return heading;
        }

        if (compact) {
          return Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [heading, const SizedBox(height: 14), button!],
          );
        }

        return Row(
          children: [
            Expanded(child: heading),
            const SizedBox(width: 20),
            button!,
          ],
        );
      },
    );
  }
}

class _SectionCard extends StatelessWidget {
  const _SectionCard({
    required this.title,
    required this.subtitle,
    required this.child,
    this.trailing,
  });

  final String title;
  final String subtitle;
  final Widget child;
  final Widget? trailing;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;

    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(17),
      decoration: BoxDecoration(
        color: colors.surface,
        borderRadius: BorderRadius.circular(15),
        border: Border.all(color: colors.outlineVariant),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      title,
                      style: AppTypography.cardTitle.copyWith(
                        color: colors.onSurface,
                        fontSize: 15,
                      ),
                    ),

                    const SizedBox(height: 3),

                    Text(
                      subtitle,
                      style: AppTypography.caption.copyWith(
                        color: colors.onSurfaceVariant,
                      ),
                    ),
                  ],
                ),
              ),

              ?trailing,
            ],
          ),

          const SizedBox(height: 16),

          child,
        ],
      ),
    );
  }
}

class _GradeBadge extends StatelessWidget {
  const _GradeBadge({required this.grade});

  final String grade;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
      decoration: BoxDecoration(
        color: colors.primaryContainer,
        borderRadius: BorderRadius.circular(999),
      ),
      child: Text(
        grade,
        style: AppTypography.caption.copyWith(
          color: colors.onPrimaryContainer,
          fontSize: 9,
          fontWeight: FontWeight.w700,
        ),
      ),
    );
  }
}

class _MetaItem extends StatelessWidget {
  const _MetaItem({required this.icon, required this.text});

  final IconData icon;
  final String text;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;

    return Row(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Icon(icon, size: 14, color: colors.onSurfaceVariant),
        const SizedBox(width: 5),
        Flexible(
          child: Text(
            text,
            style: AppTypography.caption.copyWith(
              color: colors.onSurfaceVariant,
            ),
          ),
        ),
      ],
    );
  }
}

// ============================================================
// STATES
// ============================================================

class _AdminLoadingState extends StatelessWidget {
  const _AdminLoadingState({required this.message});

  final String message;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;

    return Container(
      width: double.infinity,
      padding: const EdgeInsets.symmetric(vertical: 55, horizontal: 20),
      decoration: BoxDecoration(
        color: colors.surface,
        borderRadius: BorderRadius.circular(15),
        border: Border.all(color: colors.outlineVariant),
      ),
      child: Column(
        children: [
          const SizedBox(
            width: 30,
            height: 30,
            child: CircularProgressIndicator(strokeWidth: 2.5),
          ),

          const SizedBox(height: 14),

          Text(
            message,
            textAlign: TextAlign.center,
            style: AppTypography.bodySecondary.copyWith(
              color: colors.onSurfaceVariant,
            ),
          ),
        ],
      ),
    );
  }
}

class _AdminErrorState extends StatelessWidget {
  const _AdminErrorState({
    required this.title,
    required this.message,
    required this.onRetry,
  });

  final String title;
  final String message;
  final Future<void> Function() onRetry;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;

    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(26),
      decoration: BoxDecoration(
        color: colors.surface,
        borderRadius: BorderRadius.circular(15),
        border: Border.all(color: colors.outlineVariant),
      ),
      child: Column(
        children: [
          Icon(Icons.error_outline, size: 34, color: colors.error),

          const SizedBox(height: 12),

          Text(
            title,
            textAlign: TextAlign.center,
            style: AppTypography.sectionTitle.copyWith(color: colors.onSurface),
          ),

          const SizedBox(height: 7),

          Text(
            message,
            textAlign: TextAlign.center,
            style: AppTypography.bodySecondary.copyWith(
              color: colors.onSurfaceVariant,
            ),
          ),

          const SizedBox(height: 16),

          OutlinedButton.icon(
            onPressed: onRetry,
            icon: const Icon(Icons.refresh_rounded),
            label: const Text('Try Again'),
          ),
        ],
      ),
    );
  }
}

class _AdminInlineError extends StatelessWidget {
  const _AdminInlineError({required this.message, required this.onClose});

  final String message;
  final VoidCallback onClose;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;

    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(13),
      decoration: BoxDecoration(
        color: colors.error.withValues(alpha: 0.10),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: colors.error.withValues(alpha: 0.28)),
      ),
      child: Row(
        children: [
          Icon(Icons.error_outline, color: colors.error, size: 19),

          const SizedBox(width: 9),

          Expanded(
            child: Text(
              message,
              style: AppTypography.bodySecondary.copyWith(color: colors.error),
            ),
          ),

          IconButton(
            tooltip: 'Close',
            onPressed: onClose,
            icon: const Icon(Icons.close_rounded, size: 18),
          ),
        ],
      ),
    );
  }
}

class _AdminEmptyState extends StatelessWidget {
  const _AdminEmptyState({
    required this.icon,
    required this.title,
    required this.description,
  });

  final IconData icon;
  final String title;
  final String description;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;

    return Container(
      width: double.infinity,
      padding: const EdgeInsets.symmetric(horizontal: 22, vertical: 52),
      decoration: BoxDecoration(
        color: colors.surface,
        borderRadius: BorderRadius.circular(15),
        border: Border.all(color: colors.outlineVariant),
      ),
      child: Column(
        children: [
          Container(
            width: 64,
            height: 64,
            decoration: BoxDecoration(
              color: colors.primaryContainer,
              shape: BoxShape.circle,
            ),
            child: Icon(icon, size: 29, color: colors.primary),
          ),

          const SizedBox(height: 15),

          Text(
            title,
            textAlign: TextAlign.center,
            style: AppTypography.sectionTitle.copyWith(color: colors.onSurface),
          ),

          const SizedBox(height: 7),

          Text(
            description,
            textAlign: TextAlign.center,
            style: AppTypography.bodySecondary.copyWith(
              color: colors.onSurfaceVariant,
            ),
          ),
        ],
      ),
    );
  }
}

class _MiniEmptyState extends StatelessWidget {
  const _MiniEmptyState({
    required this.icon,
    required this.title,
    required this.description,
  });

  final IconData icon;
  final String title;
  final String description;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;

    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 18),
      child: Row(
        children: [
          Container(
            width: 48,
            height: 48,
            decoration: BoxDecoration(
              color: colors.primaryContainer,
              shape: BoxShape.circle,
            ),
            child: Icon(icon, color: colors.primary),
          ),

          const SizedBox(width: 12),

          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  title,
                  style: AppTypography.cardTitle.copyWith(
                    color: colors.onSurface,
                  ),
                ),

                const SizedBox(height: 3),

                Text(
                  description,
                  style: AppTypography.caption.copyWith(
                    color: colors.onSurfaceVariant,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _AdminAccessNotice extends StatelessWidget {
  const _AdminAccessNotice();

  @override
  Widget build(BuildContext context) {
    return const SizedBox.shrink();
  }
}
// ============================================================
// DESKTOP SIDEBAR
// ============================================================

class _AdminSidebar extends StatelessWidget {
  const _AdminSidebar({
    required this.selectedSection,
    required this.onSectionSelected,
    required this.onLogout,
  });

  final _AdminSection selectedSection;

  final void Function(_AdminSection section) onSectionSelected;

  final Future<void> Function() onLogout;

  @override
  Widget build(BuildContext context) {
    return Container(
      color: AppColors.primaryDark,
      padding: const EdgeInsets.fromLTRB(14, 26, 14, 18),
      child: Column(
        children: [
          const Padding(
            padding: EdgeInsets.symmetric(horizontal: 10),
            child: _Brand(),
          ),

          const SizedBox(height: 34),

          const _SidebarLabel(text: 'ADMINISTRATION'),

          _AdminNavItem(
            icon: Icons.dashboard_outlined,
            label: 'Dashboard',
            selected: selectedSection == _AdminSection.overview,
            onTap: () {
              onSectionSelected(_AdminSection.overview);
            },
          ),

          _AdminNavItem(
            icon: Icons.people_outline,
            label: 'Accounts',
            selected: selectedSection == _AdminSection.accounts,
            onTap: () {
              onSectionSelected(_AdminSection.accounts);
            },
          ),

          _AdminNavItem(
            icon: Icons.analytics_outlined,
            label: 'Classifications',
            selected: selectedSection == _AdminSection.classifications,
            onTap: () {
              onSectionSelected(_AdminSection.classifications);
            },
          ),

          _AdminNavItem(
            icon: Icons.insights_outlined,
            label: 'Analytics',
            selected: selectedSection == _AdminSection.analytics,
            onTap: () {
              onSectionSelected(_AdminSection.analytics);
            },
          ),

          const Spacer(),

          ClipRRect(
            borderRadius: BorderRadius.circular(12),
            child: SizedBox(
              height: 125,
              width: double.infinity,
              child: Stack(
                fit: StackFit.expand,
                children: [
                  Image.asset(
                    'assets/images/abakascan_auth_hero.png',
                    fit: BoxFit.cover,
                  ),

                  Container(
                    color: AppColors.primaryDark.withValues(alpha: 0.48),
                  ),

                  Align(
                    alignment: Alignment.bottomLeft,
                    child: Padding(
                      padding: const EdgeInsets.all(11),
                      child: Text(
                        'ADMIN\nCONTROL',
                        style: AppTypography.label.copyWith(
                          color: AppColors.fiberBeige,
                          fontSize: 9,
                          letterSpacing: 1.3,
                          height: 1.35,
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),

          const SizedBox(height: 10),

          _AdminNavItem(
            icon: Icons.logout_rounded,
            label: 'Log Out',
            onTap: onLogout,
          ),
        ],
      ),
    );
  }
}

class _SidebarLabel extends StatelessWidget {
  const _SidebarLabel({required this.text});

  final String text;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(12, 3, 12, 8),
      child: Align(
        alignment: Alignment.centerLeft,
        child: Text(
          text,
          style: AppTypography.caption.copyWith(
            color: Colors.white.withValues(alpha: 0.38),
            fontSize: 8,
            fontWeight: FontWeight.w700,
            letterSpacing: 1.4,
          ),
        ),
      ),
    );
  }
}

class _AdminNavItem extends StatelessWidget {
  const _AdminNavItem({
    required this.icon,
    required this.label,
    this.selected = false,
    this.onTap,
  });

  final IconData icon;
  final String label;
  final bool selected;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final foreground = selected
        ? Colors.white
        : Colors.white.withValues(alpha: 0.74);

    return Padding(
      padding: const EdgeInsets.only(bottom: 7),
      child: Material(
        color: selected ? AppColors.primary : Colors.transparent,
        borderRadius: BorderRadius.circular(9),
        child: InkWell(
          onTap: onTap,
          borderRadius: BorderRadius.circular(9),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 13, vertical: 11),
            child: Row(
              children: [
                Icon(icon, size: 19, color: foreground),

                const SizedBox(width: 12),

                Expanded(
                  child: Text(
                    label,
                    style: AppTypography.bodySecondary.copyWith(
                      color: foreground,
                      fontSize: 13,
                      fontWeight: selected ? FontWeight.w700 : FontWeight.w500,
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

// ============================================================
// MOBILE DRAWER
// ============================================================

class _AdminDrawer extends StatelessWidget {
  const _AdminDrawer({
    required this.selectedSection,
    required this.onSectionSelected,
    required this.onLogout,
  });

  final _AdminSection selectedSection;

  final void Function(_AdminSection section) onSectionSelected;

  final Future<void> Function() onLogout;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);

    return Drawer(
      backgroundColor: theme.scaffoldBackgroundColor,
      child: SafeArea(
        child: Column(
          children: [
            Container(
              width: double.infinity,
              padding: const EdgeInsets.all(20),
              color: AppColors.primaryDark,
              child: const _Brand(),
            ),

            const SizedBox(height: 12),

            _DrawerItem(
              icon: Icons.dashboard_outlined,
              label: 'Admin Dashboard',
              selected: selectedSection == _AdminSection.overview,
              onTap: () {
                Navigator.pop(context);

                onSectionSelected(_AdminSection.overview);
              },
            ),

            _DrawerItem(
              icon: Icons.people_outline,
              label: 'Accounts',
              selected: selectedSection == _AdminSection.accounts,
              onTap: () {
                Navigator.pop(context);

                onSectionSelected(_AdminSection.accounts);
              },
            ),

            _DrawerItem(
              icon: Icons.analytics_outlined,
              label: 'Classifications',
              selected: selectedSection == _AdminSection.classifications,
              onTap: () {
                Navigator.pop(context);

                onSectionSelected(_AdminSection.classifications);
              },
            ),

            _DrawerItem(
              icon: Icons.insights_outlined,
              label: 'Analytics',
              selected: selectedSection == _AdminSection.analytics,
              onTap: () {
                Navigator.pop(context);
                onSectionSelected(_AdminSection.analytics);
              },
            ),

            const Spacer(),

            const Divider(),

            _DrawerItem(
              icon: Icons.logout_rounded,
              label: 'Log Out',
              onTap: () async {
                Navigator.pop(context);
                await onLogout();
              },
            ),

            const SizedBox(height: 12),
          ],
        ),
      ),
    );
  }
}

class _DrawerItem extends StatelessWidget {
  const _DrawerItem({
    required this.icon,
    required this.label,
    this.selected = false,
    required this.onTap,
  });

  final IconData icon;
  final String label;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;

    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 2),
      child: ListTile(
        selected: selected,
        selectedColor: colors.onPrimaryContainer,
        selectedTileColor: colors.primaryContainer,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
        leading: Icon(icon),
        title: Text(label),
        onTap: onTap,
      ),
    );
  }
}

// ============================================================
// CREATE ADMIN
// ============================================================

class _CreateAdminDialog extends StatefulWidget {
  const _CreateAdminDialog();

  @override
  State<_CreateAdminDialog> createState() => _CreateAdminDialogState();
}

class _CreateAdminDialogState extends State<_CreateAdminDialog> {
  final _formKey = GlobalKey<FormState>();

  final _fullNameController = TextEditingController();

  final _emailController = TextEditingController();

  final _passwordController = TextEditingController();

  bool _obscurePassword = true;

  @override
  void dispose() {
    _fullNameController.dispose();
    _emailController.dispose();
    _passwordController.dispose();

    super.dispose();
  }

  Future<void> _submit() async {
    if (!(_formKey.currentState?.validate() ?? false)) {
      return;
    }

    final token = context.read<AuthProvider>().token;

    if (token == null || token.trim().isEmpty) {
      return;
    }

    final adminProvider = context.read<AdminProvider>();

    final success = await adminProvider.createAdministrator(
      token: token,
      fullName: _fullNameController.text.trim(),
      email: _emailController.text.trim(),
      password: _passwordController.text,
    );

    if (!mounted) {
      return;
    }

    if (success) {
      Navigator.pop(context, true);
    }
  }

  @override
  Widget build(BuildContext context) {
    final admin = context.watch<AdminProvider>();

    final colors = Theme.of(context).colorScheme;

    return AlertDialog(
      titlePadding: const EdgeInsets.fromLTRB(24, 22, 24, 0),
      contentPadding: const EdgeInsets.fromLTRB(24, 18, 24, 0),
      actionsPadding: const EdgeInsets.all(20),
      title: Row(
        children: [
          Container(
            width: 44,
            height: 44,
            decoration: BoxDecoration(
              color: colors.primaryContainer,
              shape: BoxShape.circle,
            ),
            child: Icon(
              Icons.admin_panel_settings_outlined,
              color: colors.primary,
            ),
          ),

          const SizedBox(width: 12),

          const Expanded(child: Text('Create Administrator')),
        ],
      ),
      content: SizedBox(
        width: 470,
        child: Form(
          key: _formKey,
          child: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Create an additional authorized ABAKASCAN administrator account.',
                  style: AppTypography.bodySecondary.copyWith(
                    color: colors.onSurfaceVariant,
                  ),
                ),

                const SizedBox(height: 18),

                TextFormField(
                  controller: _fullNameController,
                  enabled: !admin.creatingAdmin,
                  textInputAction: TextInputAction.next,
                  decoration: const InputDecoration(
                    labelText: 'Full Name',
                    prefixIcon: Icon(Icons.person_outline),
                  ),
                  validator: (value) {
                    if (value == null || value.trim().isEmpty) {
                      return 'Full name is required.';
                    }

                    return null;
                  },
                ),

                const SizedBox(height: 14),

                TextFormField(
                  controller: _emailController,
                  enabled: !admin.creatingAdmin,
                  keyboardType: TextInputType.emailAddress,
                  textInputAction: TextInputAction.next,
                  decoration: const InputDecoration(
                    labelText: 'Email Address',
                    prefixIcon: Icon(Icons.email_outlined),
                  ),
                  validator: (value) {
                    final email = value?.trim() ?? '';

                    if (email.isEmpty) {
                      return 'Email address is required.';
                    }

                    if (!email.contains('@')) {
                      return 'Enter a valid email address.';
                    }

                    return null;
                  },
                ),

                const SizedBox(height: 14),

                TextFormField(
                  controller: _passwordController,
                  enabled: !admin.creatingAdmin,
                  obscureText: _obscurePassword,
                  onFieldSubmitted: (_) {
                    if (!admin.creatingAdmin) {
                      _submit();
                    }
                  },
                  decoration: InputDecoration(
                    labelText: 'Password',
                    prefixIcon: const Icon(Icons.lock_outline),
                    suffixIcon: IconButton(
                      tooltip: _obscurePassword
                          ? 'Show password'
                          : 'Hide password',
                      onPressed: admin.creatingAdmin
                          ? null
                          : () {
                              setState(() {
                                _obscurePassword = !_obscurePassword;
                              });
                            },
                      icon: Icon(
                        _obscurePassword
                            ? Icons.visibility_outlined
                            : Icons.visibility_off_outlined,
                      ),
                    ),
                  ),
                  validator: (value) {
                    if (value == null || value.isEmpty) {
                      return 'Password is required.';
                    }

                    if (value.length < 8) {
                      return 'Use at least 8 characters.';
                    }

                    return null;
                  },
                ),

                if (admin.createAdminError != null) ...[
                  const SizedBox(height: 14),

                  Container(
                    width: double.infinity,
                    padding: const EdgeInsets.all(12),
                    decoration: BoxDecoration(
                      color: colors.error.withValues(alpha: 0.10),
                      borderRadius: BorderRadius.circular(10),
                    ),
                    child: Text(
                      admin.createAdminError!,
                      style: AppTypography.bodySecondary.copyWith(
                        color: colors.error,
                      ),
                    ),
                  ),
                ],

                const SizedBox(height: 16),

                Container(
                  width: double.infinity,
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    color: colors.surfaceContainerHighest,
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Icon(
                        Icons.verified_user_outlined,
                        size: 18,
                        color: colors.primary,
                      ),

                      const SizedBox(width: 8),

                      Expanded(
                        child: Text(
                          'This creates an ADMIN authorization account. '
                          'It does not assign a farmer, processor, cooperative, buyer, '
                          'researcher, or other stakeholder role.',
                          style: AppTypography.caption.copyWith(
                            color: colors.onSurfaceVariant,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
      actions: [
        TextButton(
          onPressed: admin.creatingAdmin
              ? null
              : () {
                  context.read<AdminProvider>().clearCreateAdminError();

                  Navigator.pop(context, false);
                },
          child: const Text('Cancel'),
        ),

        FilledButton.icon(
          style: FilledButton.styleFrom(
            backgroundColor: AppColors.primaryDark,
            foregroundColor: Colors.white,
          ),
          onPressed: admin.creatingAdmin ? null : _submit,
          icon: admin.creatingAdmin
              ? const SizedBox(
                  width: 17,
                  height: 17,
                  child: CircularProgressIndicator(
                    strokeWidth: 2,
                    color: Colors.white,
                  ),
                )
              : const Icon(Icons.person_add_alt_1_outlined),
          label: Text(
            admin.creatingAdmin ? 'Creating...' : 'Create Administrator',
          ),
        ),
      ],
    );
  }
}

// ============================================================
// CLASSIFICATION DETAILS DIALOG
// ============================================================

void _showClassificationDetails(
  BuildContext context,
  AdminClassificationRecordModel record,
) {
  final confidence = _confidence(record.confidencePercentage);

  showDialog<void>(
    context: context,
    builder: (dialogContext) {
      final colors = Theme.of(dialogContext).colorScheme;

      return AlertDialog(
        title: Row(
          children: [
            Icon(Icons.analytics_outlined, color: colors.primary),

            const SizedBox(width: 10),

            const Expanded(child: Text('Classification Details')),
          ],
        ),
        content: SizedBox(
          width: 470,
          child: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Container(
                  width: double.infinity,
                  padding: const EdgeInsets.all(16),
                  decoration: BoxDecoration(
                    color: colors.primaryContainer,
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'GRADE',
                        style: AppTypography.label.copyWith(
                          color: colors.primary,
                          fontSize: 9,
                          letterSpacing: 1.3,
                        ),
                      ),

                      const SizedBox(height: 5),

                      Text(
                        record.predictedGrade,
                        style: AppTypography.pageTitle.copyWith(
                          color: colors.onPrimaryContainer,
                          fontSize: 28,
                        ),
                      ),
                    ],
                  ),
                ),

                const SizedBox(height: 18),

                _DialogDetail(
                  label: 'Confidence',
                  value: '${confidence.toStringAsFixed(1)}%',
                ),

                const SizedBox(height: 14),

                _DialogDetail(
                  label: 'Record ID',
                  value: record.id,
                  selectable: true,
                ),

                const SizedBox(height: 14),

                _DialogDetail(label: 'Account', value: record.ownerDisplayName),

                if (record.userEmail != null &&
                    record.userEmail!.trim().isNotEmpty) ...[
                  const SizedBox(height: 14),
                  _DialogDetail(
                    label: 'User Email',
                    value: record.userEmail!,
                    selectable: true,
                  ),
                ],

                const SizedBox(height: 14),

                _DialogDetail(
                  label: 'Date',
                  value: _formatDateTime(record.createdAt),
                ),

                if (record.modelName != null &&
                    record.modelName!.trim().isNotEmpty) ...[
                  const SizedBox(height: 14),
                  _DialogDetail(label: 'Model', value: record.modelName!),
                ],
              ],
            ),
          ),
        ),
        actions: [
          FilledButton(
            style: FilledButton.styleFrom(
              backgroundColor: AppColors.primaryDark,
              foregroundColor: Colors.white,
            ),
            onPressed: () {
              Navigator.pop(dialogContext);
            },
            child: const Text('Close'),
          ),
        ],
      );
    },
  );
}

class _DialogDetail extends StatelessWidget {
  const _DialogDetail({
    required this.label,
    required this.value,
    this.selectable = false,
  });

  final String label;
  final String value;
  final bool selectable;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          label,
          style: AppTypography.caption.copyWith(color: colors.onSurfaceVariant),
        ),

        const SizedBox(height: 4),

        if (selectable)
          SelectableText(
            value,
            style: AppTypography.body.copyWith(
              color: colors.onSurface,
              fontWeight: FontWeight.w600,
            ),
          )
        else
          Text(
            value,
            style: AppTypography.body.copyWith(
              color: colors.onSurface,
              fontWeight: FontWeight.w600,
            ),
          ),
      ],
    );
  }
}

// ============================================================
// BRAND
// ============================================================

class _Brand extends StatelessWidget {
  const _Brand({this.darkText = false});

  final bool darkText;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;

    final textColor = darkText ? colors.onSurface : Colors.white;

    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Icon(
          Icons.eco_outlined,
          color: darkText ? colors.primary : AppColors.fiberBeige,
          size: 24,
        ),

        const SizedBox(width: 9),

        Text(
          'ABAKASCAN',
          style: AppTypography.label.copyWith(
            color: textColor,
            fontSize: 14,
            fontWeight: FontWeight.w700,
            letterSpacing: 2.2,
          ),
        ),
      ],
    );
  }
}

// ============================================================
// FIBER DECORATION
// ============================================================

class _FiberLinePainter extends CustomPainter {
  const _FiberLinePainter();

  @override
  void paint(Canvas canvas, Size size) {
    for (var index = 0; index < 10; index++) {
      final y = size.height * (0.34 + index * 0.027);

      final path = Path()
        ..moveTo(-20, y)
        ..cubicTo(
          size.width * 0.28,
          y + 42,
          size.width * 0.67,
          y - 35,
          size.width + 28,
          y + 7,
        );

      canvas.drawPath(
        path,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = index % 3 == 0 ? 1.1 : 0.7
          ..color = AppColors.fiberBeige.withValues(alpha: 0.30),
      );
    }
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) {
    return false;
  }
}

// ============================================================
// HELPERS
// ============================================================

double _confidence(double value) {
  if (value <= 1) {
    return (value * 100).clamp(0.0, 100.0).toDouble();
  }

  return value.clamp(0.0, 100.0).toDouble();
}

String _shortId(String id) {
  final value = id.trim();

  if (value.length <= 8) {
    return value;
  }

  return value.substring(0, 8);
}

String _formatDate(DateTime date) {
  final local = date.toLocal();

  const months = [
    'Jan',
    'Feb',
    'Mar',
    'Apr',
    'May',
    'Jun',
    'Jul',
    'Aug',
    'Sep',
    'Oct',
    'Nov',
    'Dec',
  ];

  return '${months[local.month - 1]} '
      '${local.day}, ${local.year}';
}

String _formatDateTime(DateTime date) {
  final local = date.toLocal();

  final hour = local.hour == 0
      ? 12
      : local.hour > 12
      ? local.hour - 12
      : local.hour;

  final minute = local.minute.toString().padLeft(2, '0');

  final period = local.hour >= 12 ? 'PM' : 'AM';

  return '${_formatDate(local)} • '
      '$hour:$minute $period';
}
