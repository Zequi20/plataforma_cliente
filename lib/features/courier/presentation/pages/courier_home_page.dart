import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/ui/app_theme.dart';
import '../../../../core/ui/app_tokens.dart';
import '../../../../core/widgets/app_gradient_surface.dart';
import '../../../../core/widgets/app_pill.dart';
import '../../../auth/domain/entities/app_user.dart';
import '../../../auth/presentation/viewmodels/auth_viewmodel.dart';
import '../../../notifications/presentation/widgets/notification_bell_button.dart';

class CourierHomePage extends ConsumerStatefulWidget {
  const CourierHomePage({super.key});

  @override
  ConsumerState<CourierHomePage> createState() => _CourierHomePageState();
}

class _CourierHomePageState extends ConsumerState<CourierHomePage> {
  int _selectedIndex = 0;

  @override
  Widget build(BuildContext context) {
    final user = ref.watch(authViewModelProvider.select((state) => state.user));
    final pages = <Widget>[
      _Dashboard(user: user),
      const _EmptyPage(
        icon: Icons.local_shipping_outlined,
        title: 'Ofertas de pedidos',
        description: 'Las oportunidades de entrega aparecerán aquí.',
      ),
      const _EmptyPage(
        icon: Icons.history_rounded,
        title: 'Historial',
        description: 'Consulta tus entregas finalizadas.',
      ),
      _Account(
        user: user,
        onLogout: () => ref.read(authViewModelProvider.notifier).logout(),
      ),
    ];

    return Theme(
      data: AppTheme.elPonceLightTheme(Theme.of(context)),
      child: Scaffold(
        appBar: AppBar(
          title: Text(
            ['Inicio', 'Ofertas', 'Historial', 'Cuenta'][_selectedIndex],
          ),
          actions: const [
            NotificationBellButton(),
            SizedBox(width: AppSpacing.sm),
          ],
        ),
        body: AppGradientSurface(child: pages[_selectedIndex]),
        bottomNavigationBar: NavigationBar(
          selectedIndex: _selectedIndex,
          onDestinationSelected: (index) =>
              setState(() => _selectedIndex = index),
          destinations: const [
            NavigationDestination(
              icon: Icon(Icons.home_outlined),
              selectedIcon: Icon(Icons.home_rounded),
              label: 'Inicio',
            ),
            NavigationDestination(
              icon: Icon(Icons.local_shipping_outlined),
              selectedIcon: Icon(Icons.local_shipping_rounded),
              label: 'Ofertas',
            ),
            NavigationDestination(
              icon: Icon(Icons.history_outlined),
              selectedIcon: Icon(Icons.history_rounded),
              label: 'Historial',
            ),
            NavigationDestination(
              icon: Icon(Icons.person_outline_rounded),
              selectedIcon: Icon(Icons.person_rounded),
              label: 'Cuenta',
            ),
          ],
        ),
      ),
    );
  }
}

class _Dashboard extends StatelessWidget {
  const _Dashboard({required this.user});
  final AppUser? user;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final hasProfile = user?.courierId?.trim().isNotEmpty ?? false;
    return ListView(
      padding: AppInsets.screen,
      children: [
        Text(
          'Tu jornada',
          key: const ValueKey('courier_home_title'),
          style: theme.textTheme.headlineMedium,
        ),
        const SizedBox(height: AppSpacing.xs),
        Text(
          'Gestiona tus entregas y revisa la actividad operativa.',
          style: theme.textTheme.bodyLarge?.copyWith(
            color: scheme.onSurfaceVariant,
          ),
        ),
        const SizedBox(height: AppSpacing.xl),
        _Availability(hasProfile: hasProfile),
        const SizedBox(height: AppSpacing.lg),
        const _CourierBanner(),
        const SizedBox(height: AppSpacing.xxl),
        const _Heading(
          title: 'Pedido activo',
          description: 'Información prioritaria de la entrega en curso.',
        ),
        const SizedBox(height: AppSpacing.md),
        const _EmptyCard(
          icon: Icons.route_outlined,
          title: 'No tienes un pedido activo',
          description:
              'Al aceptar una oferta verás el origen, destino, tiempo y acción siguiente.',
        ),
        const SizedBox(height: AppSpacing.xxl),
        const _Heading(
          title: 'Cola operativa',
          description: 'Próximas paradas y entregas asignadas.',
        ),
        const SizedBox(height: AppSpacing.md),
        const _EmptyCard(
          icon: Icons.format_list_bulleted_rounded,
          title: 'Tu cola está despejada',
          description: 'Las siguientes entregas aparecerán en esta sección.',
        ),
        const SizedBox(height: AppSpacing.xxl),
      ],
    );
  }
}

class _Availability extends StatelessWidget {
  const _Availability({required this.hasProfile});
  final bool hasProfile;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final statusColor = hasProfile
        ? AppColors.success
        : scheme.onSurfaceVariant;
    return Material(
      color: scheme.surface,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(AppRadii.large),
        side: BorderSide(color: scheme.outlineVariant),
      ),
      child: Padding(
        padding: AppInsets.card,
        child: Row(
          children: [
            Container(
              width: 52,
              height: 52,
              decoration: BoxDecoration(
                color: scheme.primaryContainer,
                borderRadius: BorderRadius.circular(AppRadii.medium),
              ),
              child: Icon(Icons.delivery_dining_rounded, color: scheme.primary),
            ),
            const SizedBox(width: AppSpacing.lg),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text('Disponibilidad', style: theme.textTheme.titleMedium),
                  const SizedBox(height: AppSpacing.xs),
                  Text(
                    hasProfile
                        ? 'Perfil listo para operar'
                        : 'Completa la asociación de tu perfil',
                    style: theme.textTheme.bodySmall,
                  ),
                ],
              ),
            ),
            AppPill(
              color: statusColor.withValues(alpha: .10),
              borderColor: statusColor.withValues(alpha: .26),
              child: Text(
                hasProfile ? 'Listo' : 'Pendiente',
                style: theme.textTheme.labelMedium?.copyWith(
                  color: statusColor,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _CourierBanner extends StatelessWidget {
  const _CourierBanner();

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    return Container(
      padding: const EdgeInsets.all(AppSpacing.lg),
      decoration: BoxDecoration(
        color: scheme.primary,
        borderRadius: BorderRadius.circular(AppRadii.large),
      ),
      child: Row(
        children: [
          Icon(Icons.campaign_outlined, color: scheme.onPrimary, size: 28),
          const SizedBox(width: AppSpacing.md),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Novedades para repartidores',
                  style: theme.textTheme.titleSmall?.copyWith(
                    color: scheme.onPrimary,
                  ),
                ),
                const SizedBox(height: AppSpacing.xs),
                Text(
                  'Los comunicados, campañas e incentivos aparecerán aquí.',
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: scheme.onPrimary.withValues(alpha: .86),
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

class _Heading extends StatelessWidget {
  const _Heading({required this.title, required this.description});
  final String title;
  final String description;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(title, style: theme.textTheme.titleLarge),
        const SizedBox(height: AppSpacing.xs),
        Text(description, style: theme.textTheme.bodySmall),
      ],
    );
  }
}

class _EmptyCard extends StatelessWidget {
  const _EmptyCard({
    required this.icon,
    required this.title,
    required this.description,
  });
  final IconData icon;
  final String title;
  final String description;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    return Material(
      color: scheme.surface,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(AppRadii.medium),
        side: BorderSide(color: scheme.outlineVariant),
      ),
      child: Padding(
        padding: AppInsets.card,
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Icon(icon, color: scheme.primary, size: AppIconSizes.large),
            const SizedBox(width: AppSpacing.md),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(title, style: theme.textTheme.titleSmall),
                  const SizedBox(height: AppSpacing.xs),
                  Text(description, style: theme.textTheme.bodySmall),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _EmptyPage extends StatelessWidget {
  const _EmptyPage({
    required this.icon,
    required this.title,
    required this.description,
  });
  final IconData icon;
  final String title;
  final String description;

  @override
  Widget build(BuildContext context) {
    return ListView(
      padding: AppInsets.screen,
      children: [
        _Heading(title: title, description: description),
        const SizedBox(height: AppSpacing.xl),
        _EmptyCard(
          icon: icon,
          title: 'Sin información disponible',
          description:
              'Esta sección está preparada para mostrar datos cuando el servicio los provea.',
        ),
      ],
    );
  }
}

class _Account extends StatelessWidget {
  const _Account({required this.user, required this.onLogout});
  final AppUser? user;
  final VoidCallback onLogout;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final hasProfile = user?.courierId?.trim().isNotEmpty ?? false;
    return ListView(
      padding: AppInsets.screen,
      children: [
        Text('Cuenta y perfil', style: theme.textTheme.headlineMedium),
        const SizedBox(height: AppSpacing.xs),
        Text(
          'Datos de acceso y estado de tu perfil operativo.',
          style: theme.textTheme.bodyLarge?.copyWith(
            color: scheme.onSurfaceVariant,
          ),
        ),
        const SizedBox(height: AppSpacing.xl),
        Material(
          color: scheme.surface,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(AppRadii.large),
            side: BorderSide(color: scheme.outlineVariant),
          ),
          child: Padding(
            padding: AppInsets.card,
            child: Column(
              children: [
                _AccountRow(
                  icon: Icons.mail_outline_rounded,
                  label: 'Correo electrónico',
                  value: user?.email ?? 'No disponible',
                ),
                const Divider(height: AppSpacing.xxl),
                _AccountRow(
                  icon: Icons.verified_user_outlined,
                  label: 'Perfil de repartidor',
                  value: hasProfile ? 'Asociado' : 'Pendiente de asociación',
                ),
              ],
            ),
          ),
        ),
        const SizedBox(height: AppSpacing.xl),
        OutlinedButton.icon(
          onPressed: onLogout,
          icon: const Icon(Icons.logout_rounded),
          label: const Text('Cerrar sesión'),
        ),
      ],
    );
  }
}

class _AccountRow extends StatelessWidget {
  const _AccountRow({
    required this.icon,
    required this.label,
    required this.value,
  });
  final IconData icon;
  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Row(
      children: [
        Icon(icon, color: theme.colorScheme.primary),
        const SizedBox(width: AppSpacing.md),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(label, style: theme.textTheme.bodySmall),
              const SizedBox(height: 2),
              Text(value, style: theme.textTheme.titleSmall),
            ],
          ),
        ),
      ],
    );
  }
}
