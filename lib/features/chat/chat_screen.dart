import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:driver_app/core/constants/app_colors.dart';
import 'package:driver_app/core/data/models.dart';

class ChatScreen extends StatefulWidget {
  final Mission mission;
  const ChatScreen({super.key, required this.mission});
  @override
  State<ChatScreen> createState() => _ChatScreenState();
}

class _ChatScreenState extends State<ChatScreen> {
  final _ctrl = TextEditingController();
  final _scroll = ScrollController();
  late List<ChatMessage> _msgs;

  @override
  void initState() {
    super.initState();
    _msgs = List.from(widget.mission.chatMessages);
  }

  @override
  void dispose() {
    _ctrl.dispose();
    _scroll.dispose();
    super.dispose();
  }

  void _send(String text) {
    if (text.trim().isEmpty) return;
    final msg = ChatMessage(
        id: 'c${DateTime.now().millisecondsSinceEpoch}',
        text: text.trim(),
        isFromDriver: true,
        timestamp: DateTime.now());
    setState(() {
      _msgs.add(msg);
      widget.mission.chatMessages.add(msg);
    });
    _ctrl.clear();
    _scrollBottom();
    Future.delayed(const Duration(milliseconds: 1400), () {
      if (!mounted) return;
      final replies = [
        'D\'accord merci ! 🙏',
        'Bien reçu 👍',
        'Je vous attends à l\'entrée',
        'Merci, à tout à l\'heure !',
        'OK, parfait 😊'
      ];
      final reply = ChatMessage(
          id: 'r${DateTime.now().millisecondsSinceEpoch}',
          text: replies[DateTime.now().second % replies.length],
          isFromDriver: false,
          timestamp: DateTime.now());
      setState(() {
        _msgs.add(reply);
        widget.mission.chatMessages.add(reply);
      });
      _scrollBottom();
    });
  }

  void _scrollBottom() => Future.delayed(const Duration(milliseconds: 80), () {
        if (_scroll.hasClients) {
          _scroll.animateTo(_scroll.position.maxScrollExtent,
              duration: const Duration(milliseconds: 300), curve: Curves.easeOut);
        }
      });

  @override
  Widget build(BuildContext context) {
    final m = widget.mission;
    return Scaffold(
      backgroundColor: AppColors.background,
      appBar: AppBar(
          title: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Text(m.clientName, maxLines: 1, overflow: TextOverflow.ellipsis),
        Text(m.service.label, style: const TextStyle(fontSize: 12, color: AppColors.primary))
      ])),
      body: Column(
        children: [
          // Messages
          Expanded(
              child: ListView.builder(
            controller: _scroll,
            padding: const EdgeInsets.fromLTRB(14, 16, 14, 8),
            itemCount: _msgs.length,
            itemBuilder: (_, i) =>
                _Bubble(msg: _msgs[i], clientName: m.clientName, clientColor: m.service.color),
          )),

          // Quick replies
          Container(
            height: 46,
            color: Colors.transparent,
            child: ListView(
              scrollDirection: Axis.horizontal,
              padding: const EdgeInsets.symmetric(horizontal: 14),
              children: const [
                'J\'arrive bientôt 🚗',
                'Sur place ! 📍',
                'Lavage terminé ✅',
                'Clés rendues 🔑',
                'Merci ! 🙏',
              ]
                  .map((r) => GestureDetector(
                        onTap: () => _send(r),
                        child: Container(
                          margin: const EdgeInsets.only(right: 8),
                          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
                          decoration: BoxDecoration(
                            color: AppColors.surface,
                            borderRadius: BorderRadius.circular(20),
                            border: Border.all(color: AppColors.primary.withValues(alpha: 0.3)),
                            boxShadow: [
                              BoxShadow(
                                  color: AppColors.text.withValues(alpha: 0.04), blurRadius: 8)
                            ],
                          ),
                          child: Text(r,
                              style: GoogleFonts.inter(
                                  fontSize: 13,
                                  fontWeight: FontWeight.w500,
                                  color: AppColors.primary)),
                        ),
                      ))
                  .toList(),
            ),
          ),
          const SizedBox(height: 8),

          // Input
          Container(
            padding: EdgeInsets.fromLTRB(16, 12, 16, MediaQuery.of(context).padding.bottom + 12),
            decoration: BoxDecoration(
              color: AppColors.surface,
              boxShadow: [
                BoxShadow(
                    color: AppColors.text.withValues(alpha: 0.06),
                    blurRadius: 16,
                    offset: const Offset(0, -4))
              ],
            ),
            child: Row(children: [
              Expanded(
                child: Container(
                  padding: const EdgeInsets.symmetric(horizontal: 16),
                  decoration: BoxDecoration(
                      color: const Color(0xFFF0EDE6), borderRadius: BorderRadius.circular(24)),
                  child: TextField(
                    controller: _ctrl,
                    onSubmitted: _send,
                    style: GoogleFonts.inter(fontSize: 14, color: AppColors.text),
                    decoration: InputDecoration(
                      hintText: 'Écrire un message...',
                      border: InputBorder.none,
                      hintStyle: GoogleFonts.inter(color: AppColors.textHint, fontSize: 14),
                      contentPadding: const EdgeInsets.symmetric(vertical: 13),
                      fillColor: Colors.transparent,
                      filled: true,
                    ),
                  ),
                ),
              ),
              const SizedBox(width: 10),
              GestureDetector(
                onTap: () => _send(_ctrl.text),
                child: Container(
                  width: 48,
                  height: 48,
                  decoration: BoxDecoration(
                    gradient: AppColors.gradientPrimary,
                    borderRadius: BorderRadius.circular(16),
                    boxShadow: [
                      BoxShadow(
                          color: AppColors.primary.withValues(alpha: 0.35),
                          blurRadius: 10,
                          offset: const Offset(0, 4))
                    ],
                  ),
                  child: const Icon(Icons.send_rounded, color: Colors.white, size: 20),
                ),
              ),
            ]),
          ),
        ],
      ),
    );
  }
}

class _Bubble extends StatelessWidget {
  final ChatMessage msg;
  final String clientName;
  final Color clientColor;
  const _Bubble({required this.msg, required this.clientName, required this.clientColor});

  @override
  Widget build(BuildContext context) {
    final isMe = msg.isFromDriver;
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.end,
        mainAxisAlignment: isMe ? MainAxisAlignment.end : MainAxisAlignment.start,
        children: [
          if (!isMe) ...[
            Container(
              width: 32,
              height: 32,
              decoration: BoxDecoration(
                gradient: LinearGradient(colors: [clientColor, clientColor.withValues(alpha: 0.7)]),
                shape: BoxShape.circle,
              ),
              child: Center(
                  child: Text(
                clientName.split(' ').map((w) => w.isNotEmpty ? w[0] : '').take(1).join(),
                style: GoogleFonts.outfit(
                    color: Colors.white, fontWeight: FontWeight.w700, fontSize: 13),
              )),
            ),
            const SizedBox(width: 8),
          ],
          Flexible(
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 11),
              decoration: BoxDecoration(
                gradient: isMe ? AppColors.gradientPrimary : null,
                color: isMe ? null : AppColors.surface,
                borderRadius: BorderRadius.only(
                  topLeft: const Radius.circular(18),
                  topRight: const Radius.circular(18),
                  bottomLeft: Radius.circular(isMe ? 18 : 4),
                  bottomRight: Radius.circular(isMe ? 4 : 18),
                ),
                boxShadow: [
                  BoxShadow(
                      color: (isMe ? AppColors.primary : AppColors.text).withValues(alpha: 0.1),
                      blurRadius: 8,
                      offset: const Offset(0, 2))
                ],
              ),
              child: Column(
                  crossAxisAlignment: isMe ? CrossAxisAlignment.end : CrossAxisAlignment.start,
                  children: [
                    Text(msg.text,
                        style: GoogleFonts.inter(
                            fontSize: 14,
                            color: isMe ? Colors.white : AppColors.text,
                            height: 1.4)),
                    const SizedBox(height: 4),
                    Row(mainAxisSize: MainAxisSize.min, children: [
                      Text(
                          '${msg.timestamp.hour.toString().padLeft(2, '0')}:${msg.timestamp.minute.toString().padLeft(2, '0')}',
                          style: GoogleFonts.inter(
                              fontSize: 10, color: isMe ? Colors.white70 : AppColors.textHint)),
                      if (isMe) ...[
                        const SizedBox(width: 3),
                        const Icon(Icons.done_all_rounded, size: 13, color: Color(0xFFB3FFDB))
                      ],
                    ]),
                  ]),
            ),
          ),
        ],
      ),
    );
  }
}
