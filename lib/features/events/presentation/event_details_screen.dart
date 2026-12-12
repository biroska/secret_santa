import '../../../widgets/app_snack_bar.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:local_auth/local_auth.dart';

import '../../../utils/app_navigation.dart';
import '../../../widgets/app_card.dart';
import '../../../widgets/user_avatar.dart';
import '../../../dtos/event_card_dto.dart';
import '../../../services/firestore/event_service.dart';
import '../../../services/firestore/draw_service.dart';
import '../../../services/draw/draw_feasibility_validator.dart';
import '../../../theme/app_colors.dart';
import 'adicionar_pessoa_screen.dart';
import 'edit_event_screen.dart';
import 'event_title_card.dart';

class EventDetailsScreen extends StatefulWidget {
  final String eventId;

  const EventDetailsScreen({super.key, required this.eventId});

  @override
  State<EventDetailsScreen> createState() => _EventDetailsScreenState();
}

class _EventDetailsScreenState extends State<EventDetailsScreen> {
  late final EventService _eventService;
  late final DrawService _drawService;
  Future<EventCardDto?>? _eventFuture;
  final TextEditingController _searchController = TextEditingController();
  String _searchQuery = '';
  bool _isFriendRevealVisible = false;
  bool _isFriendRevealLoading = false;
  bool _isDrawLoading = false;
  bool _isDrawValidationLoading = false;
  OverlayEntry? _drawLoadingOverlay;
  Map<String, dynamic>? _revealedParticipant;
  List<_RevealedDependentDraw> _revealedDependentDraws = [];

  @override
  void initState() {
    super.initState();
    _eventService = EventService();
    _drawService = DrawService();
    _fetchEventDetails();
  }

  @override
  void dispose() {
    _removeDrawLoadingOverlay();
    _searchController.dispose();
    super.dispose();
  }

  void _removeDrawLoadingOverlay() {
    final overlayEntry = _drawLoadingOverlay;
    if (overlayEntry == null) return;

    _drawLoadingOverlay = null;
    overlayEntry.remove();
    overlayEntry.dispose();
    if (mounted && _isDrawLoading) {
      setState(() => _isDrawLoading = false);
    }
  }

  void _showDrawLoadingOverlay() {
    if (_isDrawLoading) return;
    setState(() => _isDrawLoading = true);

    _drawLoadingOverlay = OverlayEntry(
      builder: (overlayContext) => Stack(
        fit: StackFit.expand,
        children: [
          ModalBarrier(
            dismissible: false,
            color: Theme.of(
              overlayContext,
            ).colorScheme.scrim.withValues(alpha: 0.26),
          ),
          Center(
            child: Semantics(
              liveRegion: true,
              label: 'Realizando sorteio',
              child: Card(
                child: Padding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 24,
                    vertical: 20,
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      const CircularProgressIndicator(),
                      const SizedBox(width: 20),
                      Flexible(
                        child: Text(
                          'Realizando sorteio...',
                          style: Theme.of(overlayContext).textTheme.bodyLarge,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    );
    Overlay.of(context, rootOverlay: true).insert(_drawLoadingOverlay!);
  }

  @override
  void didUpdateWidget(covariant EventDetailsScreen oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.eventId != oldWidget.eventId) {
      _fetchEventDetails();
    }
  }

  Future<void> _fetchEventDetails() async {
    setState(() {
      _isFriendRevealVisible = false;
      _isFriendRevealLoading = false;
      _revealedParticipant = null;
      _revealedDependentDraws = [];
      _eventFuture = _eventService.getEventById(widget.eventId);
    });
  }

  Future<void> _refreshEventDetails() async {
    try {
      setState(() {
        _isFriendRevealVisible = false;
        _isFriendRevealLoading = false;
        _revealedParticipant = null;
        _revealedDependentDraws = [];
      });
      final refreshedEvent = await _eventService.getEventById(widget.eventId);
      if (!mounted) return;

      setState(() {
        _eventFuture = Future.value(refreshedEvent);
      });

      if (refreshedEvent == null) {
        AppSnackBar.error(
          context,
          'Não foi possível atualizar os participantes no momento.',
        );
      }
    } catch (e) {
      if (!mounted) return;
      AppSnackBar.error(context, 'Erro ao atualizar os dados do evento: $e');
    }
  }

  Future<void> _confirmDeleteEvent(
    BuildContext context,
    EventCardDto event,
  ) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('Excluir evento?'),
        content: Text(
          'Você está prestes a remover o evento "${event.name}". Essa ação não pode ser desfeita.',
        ),
        actions: [
          ElevatedButton(
            onPressed: () => Navigator.of(dialogContext).pop(false),
            child: const Text('Cancelar'),
          ),
          ElevatedButton.icon(
            onPressed: () => Navigator.of(dialogContext).pop(true),
            icon: const Icon(Icons.delete_outline_rounded),
            label: const Text('Excluir'),
          ),
        ],
      ),
    );

    if (confirmed != true) {
      return;
    }

    try {
      await _eventService.deleteEvent(event.id);
      if (!context.mounted) return;
      AppNavigation.back(context, true);
    } catch (e) {
      if (!context.mounted) return;
      AppSnackBar.error(context, 'Não foi possível excluir o evento: $e');
    }
  }

  Future<void> _editEvent(EventCardDto event) async {
    final changed = await Navigator.of(context).push<bool>(
      MaterialPageRoute(
        builder: (_) => EditEventScreen(
          event: event,
          onParticipantsChanged: _refreshEventDetails,
        ),
      ),
    );
    if (changed == true && mounted) {
      await _refreshEventDetails();
    }
  }

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    final appColors = AppColors.of(context);
    return FutureBuilder<EventCardDto?>(
      future: _eventFuture,
      builder: (context, snapshot) {
        if (snapshot.connectionState == ConnectionState.waiting) {
          return const Scaffold(
            body: Center(child: CircularProgressIndicator()),
          );
        }

        if (snapshot.hasError || !snapshot.hasData || snapshot.data == null) {
          return Scaffold(
            body: Center(
              child: Text(
                'Erro ao carregar evento${snapshot.hasError ? ': ${snapshot.error}' : ''}',
              ),
            ),
          );
        }

        final event = snapshot.data!;
        final filteredParticipants = _filteredParticipants(event);
        final hasSearchQuery = _searchQuery.trim().isNotEmpty;
        final shouldShowRevealBanner =
            event.drawDate != null && event.drawDate!.isBefore(DateTime.now());
        final currentUser = FirebaseAuth.instance.currentUser;
        final currentUserId = currentUser?.uid ?? '';
        final isAdmin =
            currentUserId.isNotEmpty && currentUserId == event.adminId;
        final canValidateDraw =
            currentUser?.uid == 'Gj0YNtyFsQXNOrjgYPj6OJ2WarC2' &&
            currentUser?.email?.toLowerCase() == 'biroska@gmail.com' &&
            event.status == 'DRAWN';
        final shouldShowRevealedParticipantCard =
            shouldShowRevealBanner && _isFriendRevealVisible;

        return Scaffold(
          appBar: AppBar(
            title: const Text('Evento'),
            centerTitle: true,
            leading: IconButton(
              icon: const Icon(Icons.arrow_back_ios_new_rounded),
              onPressed: () => AppNavigation.back(context),
            ),
          ),
          body: SafeArea(
            child: RefreshIndicator(
              onRefresh: _refreshEventDetails,
              child: SingleChildScrollView(
                physics: const AlwaysScrollableScrollPhysics(),
                child: Column(
                  children: [
                    const SizedBox(height: 18),
                    _buildHeader(context, event, isAdmin, canValidateDraw),
                    Padding(
                      padding: const EdgeInsets.fromLTRB(16, 18, 16, 28),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          _buildSummaryCard(event, colorScheme, appColors),
                          const SizedBox(height: 18),
                          if (isAdmin &&
                              !shouldShowRevealBanner &&
                              event.participants.length >= 3)
                            PopScope(
                              canPop: !_isDrawLoading,
                              child: _buildAdminDrawCard(),
                            ),
                          if (isAdmin &&
                              !shouldShowRevealBanner &&
                              event.participants.length >= 3)
                            const SizedBox(height: 8),
                          if (shouldShowRevealBanner &&
                              !shouldShowRevealedParticipantCard)
                            _buildRevealBanner(),
                          if (shouldShowRevealBanner &&
                              shouldShowRevealedParticipantCard)
                            _buildRevealedParticipantCards(),
                          if (shouldShowRevealBanner)
                            const SizedBox(height: 12),
                          _buildGiftListCard(),
                          const SizedBox(height: 12),
                          Row(
                            crossAxisAlignment: CrossAxisAlignment.center,
                            children: [
                              Row(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  Text(
                                    'Participantes',
                                    style: Theme.of(context)
                                        .textTheme
                                        .titleMedium
                                        ?.copyWith(
                                          fontSize: 18,
                                          fontWeight: FontWeight.w500,
                                          color: colorScheme.onSurface,
                                        ),
                                  ),
                                  const SizedBox(width: 4),
                                  Text(
                                    '${event.participants.length}',
                                    style: Theme.of(context)
                                        .textTheme
                                        .titleMedium
                                        ?.copyWith(
                                          fontSize: 18,
                                          fontWeight: FontWeight.normal,
                                          color: colorScheme.onSurfaceVariant,
                                        ),
                                  ),
                                ],
                              ),
                              const Spacer(),
                              if (!shouldShowRevealBanner)
                                TextButton.icon(
                                  onPressed: () async {
                                    await Navigator.of(context).push<bool>(
                                      MaterialPageRoute(
                                        builder: (_) => AdicionarPessoaScreen(
                                          eventId: widget.eventId,
                                        ),
                                      ),
                                    );
                                    if (mounted) {
                                      await _refreshEventDetails();
                                    }
                                  },
                                  icon: const Icon(Icons.add, size: 22),
                                  label: const Text('Convidar'),
                                  style: TextButton.styleFrom(
                                    foregroundColor: colorScheme.primary,
                                    padding: EdgeInsets.zero,
                                    minimumSize: const Size(0, 0),
                                  ),
                                ),
                            ],
                          ),
                          const SizedBox(height: 10),
                          _buildSearchField(),
                          const SizedBox(height: 14),
                          if (filteredParticipants.isEmpty)
                            Padding(
                              padding: const EdgeInsets.symmetric(
                                vertical: 8.0,
                              ),
                              child: Text(
                                hasSearchQuery
                                    ? 'Nenhum participante encontrado'
                                    : 'Nenhum participante ainda',
                                style: TextStyle(
                                  color: colorScheme.onSurfaceVariant,
                                ),
                              ),
                            )
                          else
                            Column(
                              children: filteredParticipants.map((p) {
                                final rawName =
                                    (p['name'] as String?)?.trim() ??
                                    (p['userId'] as String? ?? 'Usuário');
                                final name = _getFirstName(rawName);
                                final role = ((p['role'] as String?) ?? '')
                                    .toUpperCase();
                                String badgeLabel;
                                Color badgeColor;
                                Color badgeTextColor;

                                if (role == 'ADMIN') {
                                  badgeLabel = 'Organizador';
                                  badgeColor = appColors.infoContainer;
                                  badgeTextColor = appColors.onInfoContainer;
                                } else if (role == 'DEPENDENT') {
                                  badgeLabel = 'Dependente';
                                  badgeColor = appColors.warningContainer;
                                  badgeTextColor = appColors.onWarningContainer;
                                } else {
                                  badgeLabel = 'Participante';
                                  badgeColor = appColors.successContainer;
                                  badgeTextColor = appColors.onSuccessContainer;
                                }

                                final photoUrl =
                                    (p['photoUrl'] as String?) ?? '';
                                final isDependent =
                                    (p['isDependent'] as bool? ?? false) ==
                                    true;
                                final canSortResponsible =
                                    (p['canSortResponsible'] as bool? ??
                                        false) ==
                                    true;
                                final warningText =
                                    isDependent && !canSortResponsible
                                    ? 'Não sorteia os responsáveis'
                                    : null;

                                return Padding(
                                  padding: const EdgeInsets.only(bottom: 12),
                                  child: _buildParticipantItem(
                                    name: name,
                                    badge: badgeLabel,
                                    badgeColor: badgeColor,
                                    badgeTextColor: badgeTextColor,
                                    showBadge: true,
                                    warningText: warningText,
                                    avatarUrl: photoUrl.isNotEmpty
                                        ? photoUrl
                                        : null,
                                  ),
                                );
                              }).toList(),
                            ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        );
      },
    );
  }

  List<Map<String, dynamic>> _filteredParticipants(EventCardDto event) {
    final query = _searchQuery.trim().toLowerCase();
    if (query.isEmpty) {
      return event.participants;
    }

    return event.participants.where((participant) {
      final name =
          ((participant['name'] as String?) ??
                  (participant['userId'] as String?) ??
                  '')
              .toString()
              .trim();
      final userId = ((participant['userId'] as String?) ?? '')
          .toString()
          .trim();
      return name.toLowerCase().contains(query) ||
          userId.toLowerCase().contains(query);
    }).toList();
  }

  String _getFirstName(String value) {
    final normalized = value.trim();
    if (normalized.isEmpty) {
      return 'Você';
    }

    final parts = normalized
        .split(RegExp(r'\s+'))
        .where((part) => part.isNotEmpty)
        .toList();
    if (parts.isEmpty) {
      return normalized;
    }
    if (parts.length == 1) {
      return parts.first;
    }

    return '${parts[0]} ${parts[1]}';
  }

  Widget _buildHeader(
    BuildContext context,
    EventCardDto event,
    bool isAdmin,
    bool canValidateDraw,
  ) {
    return EventTitleCard(
      event: event,
      isAdmin: isAdmin,
      onBack: () => AppNavigation.back(context),
      onEdit: () => _editEvent(event),
      onDelete: () => _confirmDeleteEvent(context, event),
      showDrawValidationButton: canValidateDraw,
      onValidateDraw: _isDrawValidationLoading
          ? null
          : () => _validateEventDraw(event),
    );
  }

  Future<void> _validateEventDraw(EventCardDto event) async {
    if (_isDrawValidationLoading) return;
    setState(() {
      _isDrawValidationLoading = true;
    });

    try {
      final issues = await _drawService.validateEventDraw(event.id);
      if (!mounted) return;

      final isValid = issues.isEmpty;
      await showDialog<void>(
        context: context,
        builder: (dialogContext) => AlertDialog(
          title: Text(isValid ? 'Sorteio válido' : 'Sorteio com problemas'),
          content: SingleChildScrollView(
            child: Text(
              isValid
                  ? 'Nenhuma inconsistência foi encontrada.'
                  : issues.map((issue) => '• $issue').join('\n'),
            ),
          ),
          actions: [
            ElevatedButton(
              onPressed: () => Navigator.of(dialogContext).pop(),
              child: const Text('Fechar'),
            ),
          ],
        ),
      );
    } catch (e) {
      if (!mounted) return;
      AppSnackBar.error(context, 'Não foi possível validar o sorteio: $e');
    } finally {
      if (mounted) {
        setState(() {
          _isDrawValidationLoading = false;
        });
      }
    }
  }

  Widget _buildSummaryCard(
    EventCardDto event,
    ColorScheme colorScheme,
    AppColors appColors,
  ) {
    final dateFormat = DateFormat('dd/MM/yyyy');

    final giftValueLabel = event.maxGiftValue != null
        ? NumberFormat.currency(
            locale: 'pt_BR',
            symbol: 'R\$',
          ).format(event.maxGiftValue)
        : 'Livre';
    final drawDateLabel = event.drawDate != null
        ? dateFormat.format(event.drawDate!)
        : 'Não realizado';
    final eventDateLabel = event.eventDate != null
        ? dateFormat.format(event.eventDate!)
        : 'A definir';

    return AppCard(
      child: Column(
        children: [
          Row(
            children: [
              Container(
                width: 42,
                height: 42,
                decoration: BoxDecoration(
                  color: appColors.giftContainer,
                  borderRadius: BorderRadius.circular(10),
                ),
                child: Icon(
                  Icons.card_giftcard_rounded,
                  color: appColors.onGiftContainer,
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Text(
                  'Valor do presente: $giftValueLabel',
                  style: TextStyle(
                    fontSize: 15,
                    fontWeight: FontWeight.w700,
                    color: colorScheme.onSurface,
                    letterSpacing: 0.3,
                  ),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
              ),
            ],
          ),
          const SizedBox(height: 18),
          Row(
            children: [
              Expanded(
                child: _infoChip(
                  label: 'CRIADO EM',
                  value: dateFormat.format(event.createdAt),
                  color: colorScheme.errorContainer,
                  textColor: colorScheme.onErrorContainer,
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: _infoChip(
                  label: 'SORTEIO',
                  value: drawDateLabel,
                  color: appColors.successContainer,
                  textColor: appColors.onSuccessContainer,
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: _infoChip(
                  label: 'EVENTO',
                  value: eventDateLabel,
                  color: appColors.infoContainer,
                  textColor: appColors.onInfoContainer,
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _infoChip({
    required String label,
    required String value,
    required Color color,
    required Color textColor,
  }) {
    return Container(
      padding: const EdgeInsets.symmetric(vertical: 10, horizontal: 8),
      decoration: BoxDecoration(
        color: color,
        borderRadius: BorderRadius.circular(10),
      ),
      child: Column(
        children: [
          Text(
            label,
            style: TextStyle(
              fontSize: 11,
              fontWeight: FontWeight.w400,
              color: textColor,
            ),
          ),
          const SizedBox(height: 4),
          Text(
            value,
            style: TextStyle(
              fontSize: 12,
              fontWeight: FontWeight.w400,
              color: textColor,
            ),
            maxLines: 1,
            softWrap: false,
          ),
        ],
      ),
    );
  }

  Future<bool> _confirmDrawUnlock() async {
    if (kIsWeb) {
      AppSnackBar.error(
        context,
        'Realizar sorteio está disponível somente no app mobile.',
      );
      return false;
    }

    final localAuth = LocalAuthentication();

    try {
      final deviceSupported = await localAuth.isDeviceSupported();
      final canCheckBiometrics = await localAuth.canCheckBiometrics;

      if (!deviceSupported && !canCheckBiometrics) {
        if (!mounted) return false;
        AppSnackBar.error(
          context,
          'Este dispositivo não suporta confirmação de desbloqueio.',
        );
        return false;
      }

      final authenticated = await localAuth.authenticate(
        localizedReason:
            'Confirme o desbloqueio do seu celular para realizar o sorteio.',
        biometricOnly: false,
        persistAcrossBackgrounding: true,
      );

      if (!authenticated && mounted) {
        AppSnackBar.error(context, 'Confirmação de desbloqueio cancelada.');
      }

      return authenticated;
    } catch (e) {
      if (!mounted) return false;
      AppSnackBar.error(
        context,
        'Não foi possível confirmar o desbloqueio do celular: $e',
      );
      return false;
    }
  }

  Future<void> _showDrawConfirmationDialog() async {
    if (_isDrawLoading) return;

    final messenger = ScaffoldMessenger.maybeOf(context);
    final shouldContinue = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('Realizar sorteio?'),
        content: const Text(
          'Após confirmar o sorteio, o evento não poderá ser alterado. Deseja continuar?',
        ),
        actions: [
          ElevatedButton(
            onPressed: () => Navigator.of(dialogContext).pop(false),
            child: const Text('Cancelar'),
          ),
          ElevatedButton(
            onPressed: () => Navigator.of(dialogContext).pop(true),
            child: const Text('Confirmar'),
          ),
        ],
      ),
    );

    if (shouldContinue != true || !mounted) return;

    final currentEvent = await _eventFuture;
    if (!mounted || currentEvent == null) return;

    // Validação local (sem chamar a Cloud Function) garantindo que existe
    // uma atribuição giver->receiver possível, evitando acionar o backend
    // com uma configuração de participantes/dependentes inviável.
    final feasibility = DrawFeasibilityValidator.validateRawParticipants(
      currentEvent.participants,
    );
    if (!feasibility.isFeasible) {
      if (!mounted) return;
      await showDialog<void>(
        context: context,
        builder: (dialogContext) => AlertDialog(
          title: const Text('Sorteio inviável'),
          content: Text(feasibility.message),
          actions: [
            ElevatedButton(
              onPressed: () => Navigator.of(dialogContext).pop(),
              child: const Text('Entendi'),
            ),
          ],
        ),
      );
      return;
    }

    final isUnlockConfirmed = await _confirmDrawUnlock();
    if (!mounted || !isUnlockConfirmed) return;

    _showDrawLoadingOverlay();
    try {
      await _eventService.updateDrawDate(widget.eventId);
      // O sorteio em si (definição de quem presenteia quem) é executado no
      // backend (Cloud Function), respeitando as regras de negócio.
      await _drawService.performDraw(widget.eventId);
      if (!mounted) return;
      await _refreshEventDetails();
      AppSnackBar.successOn(messenger, 'Sorteio realizado com sucesso.');
    } on DrawException catch (e) {
      if (!mounted) return;
      AppSnackBar.errorOn(
        messenger,
        'Não foi possível realizar o sorteio: ${e.message}',
      );
    } catch (e) {
      if (!mounted) return;
      AppSnackBar.errorOn(
        messenger,
        'Não foi possível confirmar o sorteio: $e',
      );
    } finally {
      _removeDrawLoadingOverlay();
    }
  }

  Widget _buildGiftListCard() {
    final appColors = AppColors.of(context);
    return AppCard(
      color: appColors.infoContainer,
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
      child: ConstrainedBox(
        constraints: const BoxConstraints(minHeight: 40),
        child: Row(
          children: [
            Icon(
              Icons.card_giftcard_outlined,
              color: appColors.onInfoContainer,
              size: 20,
            ),
            const SizedBox(width: 10),
            Expanded(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'Lista de presentes',
                    style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                      color: appColors.onInfoContainer,
                      fontWeight: FontWeight.w500,
                    ),
                  ),
                  Text(
                    'Veja ou adicione sugestões de presentes',
                    style: Theme.of(context).textTheme.bodySmall?.copyWith(
                      color: appColors.onInfoContainer,
                      fontSize: 11,
                    ),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                ],
              ),
            ),
            const SizedBox(width: 8),
            Icon(
              Icons.chevron_right_rounded,
              color: appColors.onInfoContainer,
              size: 20,
            ),
          ],
        ),
      ),
    );
  }

  Future<bool> _confirmRevealWithDeviceUnlock() async {
    if (kIsWeb) {
      AppSnackBar.error(
        context,
        'Revelar o participante está disponível somente no app mobile.',
      );
      return false;
    }

    final localAuth = LocalAuthentication();

    try {
      final isDeviceSupported = await localAuth.isDeviceSupported();
      final canCheckBiometrics = await localAuth.canCheckBiometrics;

      if (!isDeviceSupported && !canCheckBiometrics) {
        if (!mounted) return false;
        AppSnackBar.error(
          context,
          'Este dispositivo não suporta confirmação de desbloqueio.',
        );
        return false;
      }

      final authenticated = await localAuth.authenticate(
        localizedReason:
            'Confirme o desbloqueio do seu celular para revelar o seu amigo secreto.',
        biometricOnly: false,
        persistAcrossBackgrounding: true,
      );

      if (!authenticated && mounted) {
        AppSnackBar.error(context, 'Confirmação de desbloqueio cancelada.');
      }

      return authenticated;
    } catch (e) {
      if (!mounted) return false;
      AppSnackBar.error(
        context,
        'Não foi possível confirmar o desbloqueio do celular: $e',
      );
      return false;
    }
  }

  Widget _buildAdminDrawCard() {
    final appColors = AppColors.of(context);
    return AppCard(
      onTap: kIsWeb || _isDrawLoading ? null : _showDrawConfirmationDialog,
      color: appColors.successContainer,
      padding: const EdgeInsets.fromLTRB(18, 12, 12, 10),
      child: Row(
        children: [
          Container(
            width: 42,
            height: 42,
            decoration: BoxDecoration(
              color: appColors.onSuccessContainer,
              borderRadius: BorderRadius.circular(10),
            ),
            child: Icon(
              Icons.card_giftcard_rounded,
              color: appColors.successContainer,
              // size: 32,
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: RichText(
              text: TextSpan(
                style: TextStyle(
                  color: appColors.onSuccessContainer,
                  fontSize: 16,
                  fontWeight: FontWeight.w500,
                  height: 1.3,
                ),
                children: [
                  TextSpan(
                    text: kIsWeb
                        ? 'Sorteio disponível no app mobile\n'
                        : 'Realizar sorteio\n',
                  ),
                  TextSpan(
                    text: kIsWeb
                        ? 'A confirmação segura ainda não está disponível na Web.'
                        : 'Após confirmar, o evento não poderá ser alterado.',
                    style: TextStyle(fontSize: 11, fontWeight: FontWeight.w400),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildRevealBanner() {
    final colorScheme = Theme.of(context).colorScheme;
    final appColors = AppColors.of(context);
    return AppCard(
      onTap: kIsWeb || _isFriendRevealLoading ? null : _revealMyFriend,
      color: colorScheme.errorContainer,
      padding: const EdgeInsets.fromLTRB(18, 18, 18, 16),
      child: Row(
        children: [
          Expanded(
            child: RichText(
              text: TextSpan(
                style: TextStyle(
                  color: colorScheme.onErrorContainer,
                  fontSize: 16,
                  fontWeight: FontWeight.w500,
                  height: 1.3,
                ),
                children: [
                  TextSpan(
                    text: kIsWeb
                        ? 'Acesse no app mobile\n'
                        : 'O Sorteio Já Aconteceu!\n',
                  ),
                  TextSpan(
                    text: kIsWeb
                        ? 'A confirmação segura ainda não está disponível na Web.'
                        : 'Revele o seu amigo secreto',
                    style: TextStyle(fontSize: 11, fontWeight: FontWeight.w400),
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(width: 12),
          Container(
            width: 56,
            height: 56,
            decoration: BoxDecoration(
              color: appColors.giftContainer,
              shape: BoxShape.circle,
            ),
            child: _isFriendRevealLoading
                ? Padding(
                    padding: const EdgeInsets.all(14),
                    child: CircularProgressIndicator(
                      color: appColors.onGiftContainer,
                      strokeWidth: 3,
                    ),
                  )
                : Icon(
                    Icons.card_giftcard_rounded,
                    color: appColors.onGiftContainer,
                    size: 32,
                  ),
          ),
        ],
      ),
    );
  }

  Future<void> _revealMyFriend() async {
    final confirmed = await _confirmRevealWithDeviceUnlock();
    if (!mounted || !confirmed) return;

    final eventId = widget.eventId;
    setState(() => _isFriendRevealLoading = true);
    try {
      final event = await _eventFuture;
      if (event == null) {
        throw const DrawException('Evento não encontrado.');
      }

      final draw = await _drawService.getMyDraw(eventId);
      if (!mounted || eventId != widget.eventId) return;

      final receiver = _findEventParticipant(event, draw.receiverId);
      if (receiver == null) {
        throw const DrawException(
          'O participante sorteado não foi encontrado neste evento.',
        );
      }

      final dependentDraws = <_RevealedDependentDraw>[];
      for (final dependentDraw in draw.dependentDraws) {
        final dependent = _findEventParticipant(
          event,
          dependentDraw.participantId,
        );
        final dependentReceiver = _findEventParticipant(
          event,
          dependentDraw.receiverId,
        );
        if (dependent == null || dependentReceiver == null) {
          throw const DrawException(
            'O resultado de um dependente não foi encontrado neste evento.',
          );
        }

        final dependentName = (dependent['name'] as String?)?.trim();
        dependentDraws.add(
          _RevealedDependentDraw(
            dependentName: _getFirstName(
              dependentName == null || dependentName.isEmpty
                  ? 'Dependente'
                  : dependentName,
            ),
            receiver: dependentReceiver,
          ),
        );
      }

      setState(() {
        _revealedParticipant = receiver;
        _revealedDependentDraws = dependentDraws;
        _isFriendRevealVisible = true;
      });
    } on DrawException catch (e) {
      if (!mounted || eventId != widget.eventId) return;
      AppSnackBar.error(context, e.message);
    } catch (e) {
      if (!mounted || eventId != widget.eventId) return;
      AppSnackBar.error(
        context,
        'Não foi possível revelar seu amigo secreto: $e',
      );
    } finally {
      if (mounted && eventId == widget.eventId) {
        setState(() => _isFriendRevealLoading = false);
      }
    }
  }

  Map<String, dynamic>? _findEventParticipant(
    EventCardDto event,
    String participantId,
  ) {
    for (final participant in event.participants) {
      if (participant['participantId'] == participantId) {
        return participant;
      }
    }
    return null;
  }

  Widget _buildRevealedParticipantCards() {
    final participant = _revealedParticipant;
    if (participant == null) {
      return const SizedBox.shrink();
    }

    return Column(
      children: [
        _buildRevealedParticipantCard(
          participant,
          subtitle: 'Seu amigo secreto',
        ),
        for (final dependentDraw in _revealedDependentDraws)
          _buildRevealedParticipantCard(
            dependentDraw.receiver,
            subtitle: 'Amigo secreto de ${dependentDraw.dependentName}',
          ),
      ],
    );
  }

  Widget _buildRevealedParticipantCard(
    Map<String, dynamic> participant, {
    required String subtitle,
  }) {
    final name = _getFirstName(
      (participant['name'] as String?)?.trim() ??
          (participant['userId'] as String? ?? 'Usuário'),
    );
    final photoUrl = (participant['photoUrl'] as String?) ?? '';

    return InkWell(
      onTap: () => setState(() => _isFriendRevealVisible = false),
      borderRadius: BorderRadius.circular(14),
      child: Padding(
        padding: const EdgeInsets.only(bottom: 12),
        child: _buildParticipantItem(
          name: name,
          subtitle: subtitle,
          avatarUrl: photoUrl.isNotEmpty ? photoUrl : null,
        ),
      ),
    );
  }

  Widget _buildSearchField() {
    final colorScheme = Theme.of(context).colorScheme;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 16),
      decoration: BoxDecoration(
        color: colorScheme.surfaceContainerLow,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: colorScheme.outlineVariant),
      ),
      child: Row(
        children: [
          Icon(Icons.search, color: colorScheme.onSurfaceVariant),
          const SizedBox(width: 10),
          Expanded(
            child: TextField(
              controller: _searchController,
              enabled: true,
              onChanged: (value) {
                setState(() {
                  _searchQuery = value;
                });
              },
              decoration: const InputDecoration(
                hintText: 'Buscar participante...',
                filled: false,
                border: InputBorder.none,
                enabledBorder: InputBorder.none,
                focusedBorder: InputBorder.none,
                disabledBorder: InputBorder.none,
                errorBorder: InputBorder.none,
                focusedErrorBorder: InputBorder.none,
                isDense: true,
                contentPadding: EdgeInsets.symmetric(vertical: 16),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildParticipantItem({
    required String name,
    String? subtitle,
    String? badge,
    Color? badgeColor,
    Color? badgeTextColor,
    bool showBadge = false,
    String? warningText,
    String? avatarUrl,
  }) {
    final colorScheme = Theme.of(context).colorScheme;
    return AppCard(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
      child: Row(
        children: [
          UserAvatar(photoUrl: avatarUrl),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  name,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: Theme.of(context).textTheme.titleMedium?.copyWith(
                    fontSize: 18,
                    fontWeight: FontWeight.w400,
                    color: colorScheme.onSurface,
                  ),
                ),
                if (subtitle != null && subtitle.isNotEmpty)
                  Padding(
                    padding: const EdgeInsets.only(top: 2),
                    child: Text(
                      subtitle,
                      style: Theme.of(context).textTheme.bodySmall?.copyWith(
                        fontSize: 12,
                        color: colorScheme.onSurfaceVariant,
                      ),
                    ),
                  ),
                if (warningText != null && warningText.isNotEmpty)
                  Padding(
                    padding: const EdgeInsets.only(top: 1),
                    child: Text(
                      warningText,
                      style: Theme.of(context).textTheme.bodySmall?.copyWith(
                        fontSize: 11,
                        fontWeight: FontWeight.w600,
                        height: 1.1,
                        color: colorScheme.error,
                      ),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
              ],
            ),
          ),
          if (showBadge && badge != null && badge.isNotEmpty) ...[
            const SizedBox(width: 8),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
              decoration: BoxDecoration(
                color: badgeColor ?? colorScheme.surfaceContainerHighest,
                borderRadius: BorderRadius.circular(999),
                border: Border.all(
                  color: (badgeTextColor ?? colorScheme.onSurfaceVariant)
                      .withValues(alpha: 0.4),
                ),
              ),
              child: Text(
                badge,
                style: TextStyle(
                  color: badgeTextColor ?? colorScheme.onSurfaceVariant,
                  fontWeight: FontWeight.w600,
                  fontSize: 12,
                ),
              ),
            ),
          ],
        ],
      ),
    );
  }
}

class _RevealedDependentDraw {
  const _RevealedDependentDraw({
    required this.dependentName,
    required this.receiver,
  });

  final String dependentName;
  final Map<String, dynamic> receiver;
}
