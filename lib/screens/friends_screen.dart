import 'package:flutter/cupertino.dart';
import 'package:share_plus/share_plus.dart';

import '../app/theme.dart';
import '../models/teaching.dart';
import '../services/friends_service.dart';
import '../services/notes_service.dart';
import 'compose_note_sheet.dart';

/// Opens the share sheet. [origin] anchors its popover on iPad.
typedef ShareText = Future<void> Function(String text, Rect? origin);

Future<void> _shareWithSheet(String text, Rect? origin) => SharePlus.instance
    .share(ShareParams(text: text, sharePositionOrigin: origin));

/// Invite friends, add one by code, send them notes, and choose whose words
/// may appear on my widget.
class FriendsScreen extends StatefulWidget {
  const FriendsScreen({
    super.key,
    required this.friendsService,
    required this.notesService,
    this.todaysTeaching,
    this.share = _shareWithSheet,
  });

  final FriendsService friendsService;
  final NotesService notesService;

  /// Offered as a ready-made note.
  final Teaching? todaysTeaching;

  /// Injectable for tests.
  final ShareText share;

  @override
  State<FriendsScreen> createState() => _FriendsScreenState();
}

class _FriendsScreenState extends State<FriendsScreen> {
  final _code = TextEditingController();
  List<Friend>? _friends;
  String? _loadError;
  bool _sharing = false;
  bool _adding = false;

  // Reused for the rest of the visit, so tapping Share twice doesn't use up
  // two invites.
  String? _inviteCode;

  FriendsService get _service => widget.friendsService;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    _code.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    try {
      final friends = await _service.friends();
      if (mounted) {
        setState(() {
          _friends = friends;
          _loadError = null;
        });
      }
    } on FriendsFailure catch (failure) {
      if (mounted) setState(() => _loadError = failure.message);
    }
  }

  Future<void> _shareInvite(Rect? origin) async {
    if (_sharing) return;
    setState(() => _sharing = true);
    final String code;
    try {
      code = _inviteCode ??= await _service.createInvite();
    } on FriendsFailure catch (failure) {
      if (!mounted) return;
      setState(() => _sharing = false);
      return _alert('Couldn’t create an invite', failure.message);
    }
    // The spinner is for making the code; stop it before the sheet opens.
    if (!mounted) return;
    setState(() => _sharing = false);
    await widget.share(FriendsService.inviteMessage(code), origin);
  }

  Future<void> _addFriend() async {
    final code = _code.text.trim();
    if (_adding || code.isEmpty) return;
    FocusScope.of(context).unfocus();
    setState(() => _adding = true);
    final Friend friend;
    try {
      friend = await _service.redeemInvite(code);
    } on FriendsFailure catch (failure) {
      if (!mounted) return;
      setState(() => _adding = false);
      return _alert('Couldn’t add friend', failure.message);
    }
    _code.clear();
    await _load();
    if (!mounted) return;
    setState(() => _adding = false);
    await _alert(
      'You’re friends with ${friend.name}',
      'You can now send each other a few words for your widgets.',
    );
  }

  Future<void> _setShowOnWidget(Friend friend, bool show) async {
    // Flip it straight away, and undo if the save fails.
    _replace(friend.copyWith(showOnWidget: show));
    try {
      await _service.setShowOnWidget(friend.id, show);
    } on FriendsFailure catch (failure) {
      _replace(friend);
      if (mounted) await _alert('Couldn’t change that', failure.message);
    }
  }

  Future<void> _setMuted(Friend friend, bool muted) async {
    _replace(friend.copyWith(muted: muted));
    try {
      await _service.setMuted(friend.id, muted);
    } on FriendsFailure catch (failure) {
      _replace(friend);
      if (mounted) await _alert('Couldn’t change that', failure.message);
    }
  }

  void _replace(Friend friend) {
    if (!mounted) return;
    setState(() {
      _friends = [
        for (final f in _friends ?? const <Friend>[])
          f.id == friend.id ? friend : f,
      ];
    });
  }

  Future<void> _sendNote(Friend friend) async {
    final sent = await showComposeNote(
      context,
      friend: friend,
      notesService: widget.notesService,
      todaysTeaching: widget.todaysTeaching,
    );
    if (sent && mounted) {
      await _alert(
        'Sent to ${friend.name}',
        'It’ll show on their widget shortly, and stay for 24 hours.',
      );
    }
  }

  Future<void> _showOptions(Friend friend) {
    return showCupertinoModalPopup<void>(
      context: context,
      builder: (context) => CupertinoActionSheet(
        title: Text(friend.name),
        actions: [
          CupertinoActionSheetAction(
            isDefaultAction: true,
            onPressed: () {
              Navigator.of(context).pop();
              _sendNote(friend);
            },
            child: const Text('Send a note'),
          ),
          CupertinoActionSheetAction(
            onPressed: () {
              Navigator.of(context).pop();
              _setShowOnWidget(friend, !friend.showOnWidget);
            },
            child: Text(
              friend.showOnWidget ? 'Hide from my widget' : 'Show on my widget',
            ),
          ),
          CupertinoActionSheetAction(
            onPressed: () {
              Navigator.of(context).pop();
              _setMuted(friend, !friend.muted);
            },
            child: Text(
              friend.muted ? 'Unmute notifications' : 'Mute notifications',
            ),
          ),
          CupertinoActionSheetAction(
            isDestructiveAction: true,
            onPressed: () {
              Navigator.of(context).pop();
              _confirmRemove(friend, block: false);
            },
            child: const Text('Remove friend'),
          ),
          CupertinoActionSheetAction(
            isDestructiveAction: true,
            onPressed: () {
              Navigator.of(context).pop();
              _confirmRemove(friend, block: true);
            },
            child: Text('Block ${friend.name}'),
          ),
        ],
        cancelButton: CupertinoActionSheetAction(
          onPressed: () => Navigator.of(context).pop(),
          child: const Text('Cancel'),
        ),
      ),
    );
  }

  Future<void> _confirmRemove(Friend friend, {required bool block}) async {
    final confirmed = await showCupertinoDialog<bool>(
      context: context,
      builder: (context) => CupertinoAlertDialog(
        title: Text(block ? 'Block ${friend.name}?' : 'Remove ${friend.name}?'),
        content: Text(
          block
              ? 'They won’t be able to send you anything or add you again. '
                    'They won’t be told.'
              : 'You’ll stop seeing each other’s words. You can add each '
                    'other again with a new code.',
        ),
        actions: [
          CupertinoDialogAction(
            onPressed: () => Navigator.of(context).pop(false),
            child: const Text('Cancel'),
          ),
          CupertinoDialogAction(
            isDestructiveAction: true,
            onPressed: () => Navigator.of(context).pop(true),
            child: Text(block ? 'Block' : 'Remove'),
          ),
        ],
      ),
    );
    if (confirmed != true) return;

    try {
      if (block) {
        await _service.block(friend.id);
      } else {
        await _service.removeFriend(friend.id);
      }
      if (mounted) {
        setState(() {
          _friends = [...?_friends]..removeWhere((f) => f.id == friend.id);
        });
      }
    } on FriendsFailure catch (failure) {
      if (mounted) {
        await _alert(
          block ? 'Couldn’t block' : 'Couldn’t remove friend',
          failure.message,
        );
      }
    }
  }

  Future<void> _alert(String title, String message) {
    return showCupertinoDialog<void>(
      context: context,
      builder: (context) => CupertinoAlertDialog(
        title: Text(title),
        content: Text(message),
        actions: [
          CupertinoDialogAction(
            isDefaultAction: true,
            onPressed: () => Navigator.of(context).pop(),
            child: const Text('OK'),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return CupertinoPageScaffold(
      backgroundColor: WithinColors.ink,
      // No Material ancestor here either; see AuthScreen.
      child: DefaultTextStyle(
        style: CupertinoTheme.of(context).textTheme.textStyle,
        child: CustomScrollView(
          physics: const BouncingScrollPhysics(
            parent: AlwaysScrollableScrollPhysics(),
          ),
          slivers: [
            const CupertinoSliverNavigationBar(
              largeTitle: Text('Friends'),
              backgroundColor: WithinColors.ink,
              border: null,
            ),
            CupertinoSliverRefreshControl(onRefresh: _load),
            SliverSafeArea(
              top: false,
              sliver: SliverList.list(
                children: [_inviteSection(), _addSection(), _friendsSection()],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _inviteSection() {
    return _Section(
      header: 'Invite a friend',
      footer:
          'When they tap your link (or enter your code), you’re friends and '
          'can send each other a few words for your widgets. Each invite '
          'works once.',
      children: [
        Builder(
          builder: (context) => CupertinoListTile(
            leading: const Icon(CupertinoIcons.share, color: WithinColors.sage),
            title: const Text('Share my invite link'),
            trailing: _sharing ? const CupertinoActivityIndicator() : null,
            onTap: () {
              final box = context.findRenderObject() as RenderBox?;
              _shareInvite(
                box == null ? null : box.localToGlobal(Offset.zero) & box.size,
              );
            },
          ),
        ),
      ],
    );
  }

  Widget _addSection() {
    return _Section(
      header: 'Add a friend',
      children: [
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 2),
          child: CupertinoTextField(
            controller: _code,
            enabled: !_adding,
            placeholder: 'Friend’s code, e.g. K7QX-M2PA',
            decoration: null,
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
            textCapitalization: TextCapitalization.characters,
            autocorrect: false,
            enableSuggestions: false,
            maxLength: 12,
            textInputAction: TextInputAction.done,
            onSubmitted: (_) => _addFriend(),
            suffix: Padding(
              padding: const EdgeInsets.only(right: 4),
              child: _adding
                  ? const Padding(
                      padding: EdgeInsets.symmetric(horizontal: 16),
                      child: CupertinoActivityIndicator(),
                    )
                  : CupertinoButton(
                      padding: const EdgeInsets.symmetric(horizontal: 12),
                      onPressed: _addFriend,
                      child: const Text('Add'),
                    ),
            ),
          ),
        ),
      ],
    );
  }

  Widget _friendsSection() {
    final friends = _friends;
    final Widget body;
    if (friends == null && _loadError != null) {
      body = _Message(
        _loadError!,
        action: CupertinoButton(
          onPressed: _load,
          child: const Text('Try again'),
        ),
      );
    } else if (friends == null) {
      body = const Padding(
        padding: EdgeInsets.all(20),
        child: CupertinoActivityIndicator(),
      );
    } else if (friends.isEmpty) {
      body = const _Message(
        'No friends yet. Share your invite link to get started.',
      );
    } else {
      return _Section(
        header: 'Your friends',
        footer:
            'Tap a friend to send them a note, hide them from your widget, '
            'mute them, remove them or block them.',
        children: [
          for (final friend in friends)
            CupertinoListTile(
              title: Text(friend.name),
              subtitle: switch ((friend.showOnWidget, friend.muted)) {
                (true, false) => null,
                (false, false) => const Text('Hidden from your widget'),
                (true, true) => const Text('Muted'),
                (false, true) => const Text('Hidden from your widget, muted'),
              },
              trailing: const CupertinoListTileChevron(),
              onTap: () => _showOptions(friend),
            ),
        ],
      );
    }
    return _Section(header: 'Your friends', children: [body]);
  }
}

class _Section extends StatelessWidget {
  const _Section({required this.header, this.footer, required this.children});

  final String header;
  final String? footer;
  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    final quiet = TextStyle(
      fontSize: 13,
      color: WithinColors.paper.withValues(alpha: 0.45),
    );
    return CupertinoListSection.insetGrouped(
      backgroundColor: WithinColors.ink,
      decoration: BoxDecoration(
        color: WithinColors.inkRaised,
        borderRadius: BorderRadius.circular(10),
      ),
      header: Text(header.toUpperCase(), style: quiet),
      footer: footer == null ? null : Text(footer!, style: quiet),
      children: children,
    );
  }
}

class _Message extends StatelessWidget {
  const _Message(this.text, {this.action});

  final String text;
  final Widget? action;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 16, 20, 16),
      child: Column(
        children: [
          Text(
            text,
            textAlign: TextAlign.center,
            style: TextStyle(
              fontSize: 15,
              height: 1.4,
              color: WithinColors.paper.withValues(alpha: 0.6),
            ),
          ),
          ?action,
        ],
      ),
    );
  }
}
