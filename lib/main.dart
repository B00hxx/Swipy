import 'dart:math';

import 'package:cached_network_image/cached_network_image.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:flutter/material.dart';
import 'package:flutter_card_swiper/flutter_card_swiper.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:lottie/lottie.dart';
import 'package:share_plus/share_plus.dart';

import 'login_page.dart';
import 'open_article.dart';
import 'saved_page.dart';

const brandColor = Color(0xFFE94057);

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await Firebase.initializeApp();
  runApp(const MyApp());
}

class MyApp extends StatelessWidget {
  const MyApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'Swipy News',
      debugShowCheckedModeBanner: false,
      theme: ThemeData(
        useMaterial3: true,
        colorScheme: ColorScheme.fromSeed(seedColor: brandColor),
        textTheme: GoogleFonts.poppinsTextTheme(),
      ),
      home: StreamBuilder<User?>(
        stream: FirebaseAuth.instance.authStateChanges(),
        builder: (context, snapshot) {
          if (snapshot.connectionState == ConnectionState.waiting) {
            return const Scaffold(body: Center(child: CircularProgressIndicator()));
          }
          return snapshot.hasData ? const NewsSwipeScreen() : const LoginPage();
        },
      ),
    );
  }
}

class NewsSwipeScreen extends StatefulWidget {
  const NewsSwipeScreen({super.key});

  @override
  State<NewsSwipeScreen> createState() => _NewsSwipeScreenState();
}

class _NewsSwipeScreenState extends State<NewsSwipeScreen> {
  final CardSwiperController controller = CardSwiperController();
  late Future<List<Map<String, dynamic>>> _newsFuture;
  bool _allCaughtUp = false;
  // Bumped on reset so the swiper is rebuilt from the first card.
  int _deckVersion = 0;

  @override
  void initState() {
    super.initState();
    _newsFuture = _fetchNews();
  }

  @override
  void dispose() {
    controller.dispose();
    super.dispose();
  }

  Future<List<Map<String, dynamic>>> _fetchNews() async {
    final snapshot = await FirebaseFirestore.instance.collection('news_segments').get();
    final news = snapshot.docs.map((doc) => doc.data()).toList();
    // Newest first. publishedAt is an ISO-8601 string, so string order is date order.
    news.sort((a, b) => (b['publishedAt'] ?? '').toString().compareTo((a['publishedAt'] ?? '').toString()));
    return news;
  }

  void _resetCards() {
    setState(() {
      _allCaughtUp = false;
      _deckVersion++;
      _newsFuture = _fetchNews();
    });
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.white,
      appBar: AppBar(
        title: const Text("Swipy News", style: TextStyle(fontWeight: FontWeight.bold)),
        centerTitle: true,
        backgroundColor: Colors.white,
        elevation: 0,
        leading: IconButton(
          tooltip: 'Saved articles',
          icon: const Icon(Icons.bookmarks_outlined, color: Colors.black),
          onPressed: () {
            Navigator.push(context, MaterialPageRoute(builder: (context) => const SavedPage()));
          },
        ),
        actions: [
          IconButton(
            tooltip: 'Log out',
            icon: const Icon(Icons.logout, color: Colors.black),
            onPressed: () => FirebaseAuth.instance.signOut(),
          ),
        ],
      ),
      body: _allCaughtUp ? _buildWaitScreen() : _buildCardStack(),
    );
  }

  Widget _buildCardStack() {
    return FutureBuilder<List<Map<String, dynamic>>>(
      future: _newsFuture,
      builder: (context, snapshot) {
        if (snapshot.connectionState == ConnectionState.waiting) {
          return const Center(child: CircularProgressIndicator());
        }

        if (snapshot.hasError) {
          return Center(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                const Text("Couldn't load the news."),
                const SizedBox(height: 12),
                OutlinedButton(onPressed: _resetCards, child: const Text("Try again")),
              ],
            ),
          );
        }

        final cards = snapshot.data ?? [];
        if (cards.isEmpty) {
          return const Center(child: Text("No news available yet."));
        }

        return SafeArea(
          child: Column(
            children: [
              Flexible(
                child: CardSwiper(
                  key: ValueKey(_deckVersion),
                  controller: controller,
                  cardsCount: cards.length,
                  // CardSwiper asserts this is never larger than cardsCount.
                  numberOfCardsDisplayed: min(3, cards.length),
                  backCardOffset: const Offset(0, 40),
                  padding: const EdgeInsets.all(24.0),
                  onSwipe: (previousIndex, currentIndex, direction) {
                    // Swipe left to read the full story, right to skip.
                    if (direction == CardSwiperDirection.left) {
                      openArticle(context, cards[previousIndex]['articleUrl'] as String?);
                    }
                    return true;
                  },
                  onEnd: () => setState(() => _allCaughtUp = true),
                  cardBuilder: (context, index, percentThresholdX, percentThresholdY) {
                    final data = cards[index];
                    return NewsCard(key: ValueKey(data['articleUrl']), data: data);
                  },
                ),
              ),
              const Padding(
                padding: EdgeInsets.only(bottom: 20),
                child: Text(
                  "← Read      •      Skip →",
                  style: TextStyle(color: Colors.grey, fontWeight: FontWeight.bold),
                ),
              ),
            ],
          ),
        );
      },
    );
  }

  Widget _buildWaitScreen() {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(30.0),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Lottie.network(
              'https://raw.githubusercontent.com/xvrh/lottie-flutter/master/example/assets/lottiefiles/empty_box.json',
              height: 250,
              errorBuilder: (context, error, stackTrace) {
                return const Icon(Icons.check_circle_outline, size: 100, color: Colors.green);
              },
            ),
            const SizedBox(height: 30),
            const Text(
              "You're all caught up!",
              style: TextStyle(fontSize: 24, fontWeight: FontWeight.bold),
              textAlign: TextAlign.center,
            ),
            const SizedBox(height: 10),
            Text(
              "Check back later for new stories.",
              style: TextStyle(fontSize: 16, color: Colors.grey[600]),
              textAlign: TextAlign.center,
            ),
            const SizedBox(height: 40),
            OutlinedButton(onPressed: _resetCards, child: const Text("Re-read Old Stories")),
          ],
        ),
      ),
    );
  }
}

class NewsCard extends StatefulWidget {
  final Map<String, dynamic> data;

  const NewsCard({super.key, required this.data});

  @override
  State<NewsCard> createState() => _NewsCardState();
}

class _NewsCardState extends State<NewsCard> {
  bool isSaved = false;
  bool _busy = false;
  final User? user = FirebaseAuth.instance.currentUser;

  CollectionReference<Map<String, dynamic>> get _savedCollection =>
      FirebaseFirestore.instance.collection('users').doc(user!.uid).collection('saved');

  @override
  void initState() {
    super.initState();
    _checkStatus();
  }

  Future<void> _checkStatus() async {
    if (user == null) return;
    try {
      final query = await _savedCollection.where('articleUrl', isEqualTo: widget.data['articleUrl']).get();
      if (mounted && query.docs.isNotEmpty) {
        setState(() => isSaved = true);
      }
    } catch (_) {
      // Leave the bookmark unfilled if the check fails; saving still works.
    }
  }

  Future<void> _toggleSave() async {
    if (user == null || _busy) return;
    final messenger = ScaffoldMessenger.of(context);
    final saving = !isSaved;

    // Optimistic update; rolled back below if Firestore fails.
    setState(() {
      isSaved = saving;
      _busy = true;
    });

    try {
      final existing = await _savedCollection.where('articleUrl', isEqualTo: widget.data['articleUrl']).get();
      if (saving) {
        if (existing.docs.isEmpty) {
          await _savedCollection.add({...widget.data, 'savedAt': FieldValue.serverTimestamp()});
        }
      } else {
        for (final doc in existing.docs) {
          await doc.reference.delete();
        }
      }
      messenger.showSnackBar(SnackBar(
        content: Text(saving ? "Saved to library!" : "Removed from library."),
        duration: const Duration(milliseconds: 800),
      ));
    } catch (_) {
      if (mounted) setState(() => isSaved = !saving);
      messenger.showSnackBar(const SnackBar(content: Text("Something went wrong. Please try again.")));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final url = (widget.data['articleUrl'] ?? '') as String;

    return Container(
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(20),
        boxShadow: [
          BoxShadow(color: Colors.black.withValues(alpha: 0.2), blurRadius: 15, offset: const Offset(0, 10)),
        ],
      ),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(20),
        child: Stack(
          children: [
            Positioned.fill(
              child: CachedNetworkImage(
                imageUrl: widget.data['imageUrl'] ?? '',
                fit: BoxFit.cover,
                placeholder: (context, url) => Container(color: Colors.grey[200]),
                errorWidget: (context, url, error) => Container(
                  color: Colors.grey[300],
                  child: const Icon(Icons.broken_image, color: Colors.grey),
                ),
              ),
            ),
            Positioned.fill(
              child: DecoratedBox(
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                    begin: Alignment.topCenter,
                    end: Alignment.bottomCenter,
                    colors: [
                      Colors.transparent,
                      Colors.transparent,
                      Colors.black.withValues(alpha: 0.6),
                      Colors.black.withValues(alpha: 0.9),
                    ],
                    stops: const [0.0, 0.5, 0.75, 1.0],
                  ),
                ),
              ),
            ),
            Padding(
              padding: const EdgeInsets.all(24.0),
              child: Column(
                mainAxisAlignment: MainAxisAlignment.end,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
                    decoration: BoxDecoration(color: brandColor, borderRadius: BorderRadius.circular(8)),
                    child: Text(
                      (widget.data['source'] ?? 'News').toString().toUpperCase(),
                      style: const TextStyle(color: Colors.white, fontWeight: FontWeight.bold, fontSize: 10),
                    ),
                  ),
                  const SizedBox(height: 12),
                  Text(
                    widget.data['title'] ?? "No Title",
                    style: const TextStyle(fontSize: 22, fontWeight: FontWeight.bold, color: Colors.white, height: 1.2),
                    maxLines: 3,
                    overflow: TextOverflow.ellipsis,
                  ),
                  const SizedBox(height: 8),
                  Text(
                    widget.data['summary'] ?? "No summary.",
                    style: TextStyle(fontSize: 14, color: Colors.white.withValues(alpha: 0.9), height: 1.4),
                    maxLines: 3,
                    overflow: TextOverflow.ellipsis,
                  ),
                  const SizedBox(height: 20),
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      IconButton(
                        tooltip: 'Share',
                        onPressed: url.isEmpty
                            ? null
                            : () => SharePlus.instance.share(ShareParams(text: "Check out this story: $url")),
                        icon: const Icon(Icons.share, color: Colors.white),
                      ),
                      const Text("← Swipe Left to Read", style: TextStyle(color: Colors.white70, fontSize: 12)),
                      IconButton(
                        tooltip: isSaved ? 'Remove from library' : 'Save to library',
                        onPressed: _toggleSave,
                        icon: Icon(
                          isSaved ? Icons.bookmark : Icons.bookmark_border,
                          color: isSaved ? brandColor : Colors.white,
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
