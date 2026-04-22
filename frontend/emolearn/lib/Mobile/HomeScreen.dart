import 'dart:ui';
import 'package:flutter/material.dart';
import 'Component/Component.dart';
import 'Chat/ChatScreen.dart';
import 'package:firebase_auth/firebase_auth.dart';
// ─────────────────────────────────────────────
//  App entry (remove if embedding in existing app)
// ─────────────────────────────────────────────

class HomeScreen extends StatelessWidget {
  const HomeScreen({super.key});
  @override
  Widget build(BuildContext context) => Theme(
    data: ThemeData(
      fontFamily: 'Manrope',
      colorScheme: ColorScheme.fromSeed(seedColor: const Color(0xFF6A1CF6)),
      useMaterial3: true,
    ),
    child: const CreativeMindScreen(),
  );
}

// ─────────────────────────────────────────────
//  Color palette (matches Tailwind config)
// ─────────────────────────────────────────────
class _C {
  static const onSurface = Colors.deepPurple;
  static const primary = Colors.purple;
  static const primaryContainer = Colors.purpleAccent;
  static const secondary = Color(0xFF00647B);
  static const tertiary = Color(0xFF8A4C00);
  static const onSurfaceVariant = Color(0xFF67537C);
  static const surfaceContainerHigh = Color(0xFFEFDBFF);
}

// ─────────────────────────────────────────────
//  Data model
// ─────────────────────────────────────────────

List<Course> get courses => _allCourses;

final _allCourses = <Course>[
  Course(
    id: '2',
    title: 'Modern UI/UX',
    instructor: 'Marcus Chen',
    imageUrl:
        'https://lh3.googleusercontent.com/aida-public/AB6AXuA60U7Tn6Je1xus2h1L7Bcb0s9pw_8je4anh8e_Yx4Z6fXmVl_ae2XXk0kGHs5ClNvL7dfqUYjbDaFwJaI0DvVpp1Pr9NXNKchMqBY3ibXppZsIC8GmrkaucraLYT5TjQyKQuWAPYDTFyqYxULPwnZFJg9PxEpcOFvz6Br6Ld5LTz35Vo-cvQlVxl82NiSCCmzrYI9RPCabt6fUmfRp7PnJlUnVOX_mrBqBoEbHKd5NdyxeGag6N6BtMYL2oB7yqvX1Fq7Xg1zMCD8',
    action: CardAction.button,
    badge: 'New Release',
    badgeColor: _C.secondary,
    buttonLabel: 'Resume Learning',
    buttonFilled: true,
    isFavorite: false,
  ),
  Course(
    id: '1',
    title: 'Creative Writing',
    instructor: 'Sarah J. Parker',
    imageUrl:
        'https://lh3.googleusercontent.com/aida-public/AB6AXuB-ciCp4P7E-Etk9Vdfx_mmsbk8kKR6CiSXcRncGuiHZq2Pe3q5QVelI-MHcNMC53pcs21c0HYfA07hbwbyJNiI50uJuTf1jHRE1JiIbPODDuEfFVfb5QDdsud4_kImU32h1-L8vbjsIHQzaveDcAdIfu_g8sTxuBUv14nV4EZDQQfzFKmhAr_k1ijqr3IcFneY3YYfpJa8haSlpbsM4tDuQGZAKbHvHxQhq4zdE-3oOYsmQ6RlpjmJFP9VwyiPCatubwf8qXZ0wY8',
    action: CardAction.button,
    buttonLabel: 'Enroll Course',
    buttonFilled: false,
    progress: 0.65,
    badgeColor: _C.primary,
    isFavorite: false,
  ),

  Course(
    id: '3',
    title: 'Digital Marketing',
    instructor: 'Elena Rodriguez',
    imageUrl:
        'https://lh3.googleusercontent.com/aida-public/AB6AXuCPz8THz4uswihDlTTYgpk4lJmzkbu3MrqHEmpm7EROYZZvg0eZk6qsFp8KCubNezUpVOw9MhB2iAIJYObm67xIsG8ZTW4LYU8U_dp_tDrs8PGco21rc-ZStCC3mfqWkO7eKuKxUK4WU9irfumRNy_O0pbfwvb8BSPimJLIEcWSid7M2hsV5iJNvWQ79hplJj64whMBZ-OtXTKiCBSLdrNxlsH3M3utyMdD3iKDPUMz1Z1LPg0Le4Dk5mi4lnLIxNeHxErcOeIRUeY',
    action: CardAction.button,
    buttonLabel: 'Enroll Course',
    buttonFilled: false,
    progress: 0.12,
    isFavorite: false,
  ),
  Course(
    id: '4',
    title: 'Data Science Basics',
    instructor: 'Dr. Alan Turing Jr.',
    imageUrl:
        'https://lh3.googleusercontent.com/aida-public/AB6AXuBpga05-vlNpp4L87GPHF_Uv-z_2sTZXdOJcTJ45n0b7BrKg3beWtVGn3DBi2ngP1kVbYLbXp7mppI6oo2ozPkEyH21PTiJdq0DppdO1hM03seuXCqFrFN-Lt5TUimN87xzEEVwI-aNn5zRba-6y52FF2iwUH_LP3_8iC5T4NRngitF92WQWUhCCVTnsB5d326vBpsWowl-_i2_FyU5H_EjAhXvV8qmqJTUPFLmzvX89s2R-PzrG2U47putzK0HwyhxHjMKCg6aIzQ',
    action: CardAction.button,
    badgeColor: _C.tertiary,
    progress: 0.89,
    buttonLabel: 'Enroll Course',
    buttonFilled: false,
    isFavorite: false,
  ),
  Course(
    id: '5',
    title: 'Photography',
    instructor: 'Julian Vane',
    imageUrl:
        'https://lh3.googleusercontent.com/aida-public/AB6AXuAuqICVK_ZblkV14CP265c3iuLVRiJy0R82evWDyL2Z_yv6xloBJ2y8-tzeB7ms-RJ2uYdsTv44q4IVaH6bfl0EPjx_hOK9cvFsSSlSIWXt_bvNngp4LPrCcDIxuKsZ6JA7tV9FgN0eyUlxJ4FGQclU5hRYOGBfbwQo7swETk1LRjcFwf78CQa8LKnx3XZ9VtRRvgvPN20Lew-inrGCBBS8WBjIrOuYOmrAmEndyFvxHH1XehaqXklu749nI42IOJzlyxcXc4VVW0M',
    action: CardAction.button,
    progress: 0.89,
    badge: 'Trending',
    badgeColor: _C.tertiary,
    buttonLabel: 'Enroll Course',
    buttonFilled: false,
    isFavorite: false,
  ),
  Course(
    id: '6',
    title: 'Music Theory',
    instructor: 'Maestro L. Vance',
    imageUrl:
        'https://lh3.googleusercontent.com/aida-public/AB6AXuBy87PiKWWBn_tVolfbe_5h8J0v68l-EV92slBLVNzoBVwOopjqmxQlPpSjrUW9_-NrJFPARIGxp4N-F_WHL4vawGP6ULrSueBQM_xL3WsbF11HPxCecV4pqMoVM3ePwJeHWQ_ieXW4pCobqzUzuDBJvFh-QJ_hdr3PddTcCOYxj1Vv2E2c5bkhIpJI68bjUcR5TG6-8l5jdPFFenAYzjyj5IOIzy5T_UHyuiOdaqLkunh1TVdejv0ro-JPl_c28uv7TlLTcNh6QhM',
    action: CardAction.button,
    buttonLabel: 'Enroll Course',
    buttonFilled: false,
    isFavorite: false,
  ),
];

// ─────────────────────────────────────────────
//  Main screen
// ─────────────────────────────────────────────
class CreativeMindScreen extends StatefulWidget {
  const CreativeMindScreen({super.key});
  @override
  State<CreativeMindScreen> createState() => _CreativeMindScreenState();
}

class _CreativeMindScreenState extends State<CreativeMindScreen> {
  final ScrollController _scrollController = ScrollController();
  bool _isScrolled = false;
  //bool _isOpen = false;
  @override
  void initState() {
    super.initState();
    _scrollController.addListener(() {
      final offset = _scrollController.offset;

      if (offset > 20 && !_isScrolled) {
        setState(() => _isScrolled = true);
      } else if (offset <= 20 && _isScrolled) {
        setState(() => _isScrolled = false);
      }
    });
  }

  @override
  void dispose() {
    _scrollController.dispose(); // always dispose it
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final User? currentUser = FirebaseAuth.instance.currentUser;
    final double width = MediaQuery.of(context).size.width;
    final double height = MediaQuery.of(context).size.height;
    return Stack(
      children: [
        Scaffold(
          floatingActionButton: FloatingActionButton(
            onPressed: () {
              // your action here (open chat, navigate, etc.)
            },
            backgroundColor: Colors.deepPurple,
            elevation: 6,
            shape: const CircleBorder(),

            child: IconButton(
              icon: Icon(Icons.assistant, color: Colors.white, size: 28),
              onPressed: () {
                Navigator.push(
                  context,
                  MaterialPageRoute(
                    builder: (context) => ChatScreen(userId: currentUser?.uid ?? 'guest'),
                  ),
                );
              },
            ),
          ),
          // ── only this appbar, no SliverAppBar in body ──
          appBar: PreferredSize(
            preferredSize: Size.fromHeight(_isScrolled ? 400 : 400),
            child: AnimatedCrossFade(
              duration: const Duration(milliseconds: 600),
              crossFadeState: _isScrolled
                  ? CrossFadeState.showFirst
                  : CrossFadeState.showSecond,

              // ── collapsed ──
              firstChild: Container(
                height: 80,
                color: Colors.white,
                padding: const EdgeInsets.symmetric(horizontal: 16),
                child: SafeArea(
                  child: Row(
                    children: [
                      const SizedBox(width: 8),
                      const CircleAvatar(
                        radius: 20,
                        backgroundColor: _C.primaryContainer,
                        backgroundImage: NetworkImage(
                          'https://lh3.googleusercontent.com/aida-public/AB6AXuByDHtqMedUhlpNtYC32lA2J3m8viy_lqRzW0GzLZy5rssDbRB7Jr0jGtcdcIH53sYOqwYjD_KAeEf939Nv5O8zVGjgJQfAyiWEpuHQLjKnpDPwuxGFTJtfiDHfbmPwvmI9tCjess9qLAacm05fwS8laT9CSumu__Nq-ZeXXjTud4vN3MpZEfcj7rG1e6OhCyny1d8hEtOKvGHgt32iR9EtcRO7uNf4byYoQ54jofu8eZ-BC87HpASS-7YQ0pgG2dsJ2CmDWZmMFmg',
                        ),
                      ),
                      const SizedBox(width: 8),
                      const Text(
                        'Home',
                        style: TextStyle(
                          fontSize: 18,
                          fontWeight: FontWeight.w900,
                          color: _C.onSurface,
                        ),
                      ),
                      const Spacer(),
                      IconButton(
                        onPressed: () {
                          //setState(() {_isOpen = !_isOpen;});
                        },
                        icon: Icon(Icons.notifications, color: _C.primary),
                      ),
                    ],
                  ),
                ),
              ),

              // ── expanded ──
              secondChild: Container(
                height: height * 0.48,
                child: Stack(
                  children: [
                    // ── purple background, only 80% width ──
                    Positioned(
                      left: 0,
                      top: 0,
                      right: 0, // full width
                      height: 200 * 0.80, // 80% of the container height
                      child: Container(
                        decoration: const BoxDecoration(
                          color: Colors.deepPurple,
                          borderRadius: BorderRadius.only(
                            bottomLeft: Radius.circular(24),
                            bottomRight: Radius.circular(24),
                          ),
                        ),
                      ),
                    ),

                    // ── content on top ──
                    SafeArea(
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Padding(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 16,
                              vertical: 8,
                            ),
                            child: Row(
                              children: [
                                const SizedBox(width: 6),
                                const CircleAvatar(
                                  radius: 20,
                                  backgroundColor: _C.primaryContainer,
                                  backgroundImage: NetworkImage(
                                    'https://lh3.googleusercontent.com/aida-public/AB6AXuByDHtqMedUhlpNtYC32lA2J3m8viy_lqRzW0GzLZy5rssDbRB7Jr0jGtcdcIH53sYOqwYjD_KAeEf939Nv5O8zVGjgJQfAyiWEpuHQLjKnpDPwuxGFTJtfiDHfbmPwvmI9tCjess9qLAacm05fwS8laT9CSumu__Nq-ZeXXjTud4vN3MpZEfcj7rG1e6OhCyny1d8hEtOKvGHgt32iR9EtcRO7uNf4byYoQ54jofu8eZ-BC87HpASS-7YQ0pgG2dsJ2CmDWZmMFmg',
                                  ),
                                ),
                                const SizedBox(width: 8),
                                const MyText(
                                  text: 'User',
                                  size: 20,
                                  color: Colors.white,
                                ),
                                const Spacer(),
                                IconButton(
                                  icon: const Icon(
                                    Icons.notifications,
                                    color: Colors.black,
                                    size: 26,
                                  ),
                                  onPressed: () {},
                                  //setState(() => _isOpen = !_isOpen),
                                ),
                              ],
                            ),
                          ),
                          Container(
                            width: double.infinity,
                            color: Colors.transparent,
                            padding: const EdgeInsets.symmetric(
                              horizontal: 24,
                              vertical: 12,
                            ),
                            child: Container(
                              height: 120,
                              decoration: BoxDecoration(
                                boxShadow: [
                                  BoxShadow(
                                    color: Colors.grey.withOpacity(0.5),
                                    spreadRadius: 2,
                                    blurRadius: 5,
                                    offset: const Offset(
                                      0,
                                      3,
                                    ), // changes position of shadow
                                  ),
                                ],
                                color: Colors.white,
                                borderRadius: BorderRadius.circular(12),
                              ),
                              //color: Colors.white,
                              width: width * 0.8,
                              child: Column(
                                children: [
                                  Row(
                                    children: [
                                      SizedBox(width: 16),
                                      MyText(text: 'Learned Today', size: 14),
                                      Spacer(),
                                      ElevatedButton(
                                        style: ElevatedButton.styleFrom(
                                          elevation: 0,
                                          foregroundColor: Colors.white,
                                          backgroundColor: Colors.white,
                                        ),
                                        onPressed: () {},
                                        child: MyText(
                                          text: 'My Badges',
                                          size: 14,
                                          color: Colors.deepPurple,
                                        ),
                                      ),
                                    ],
                                  ),
                                  Row(
                                    children: [
                                      SizedBox(width: 16),
                                      MyText(
                                        text: '46min ',
                                        size: 25,
                                        fontWeight: FontWeight.w700,
                                      ),
                                      MyText(
                                        text: '/ 60min',
                                        fontWeight: FontWeight.w500,
                                        size: 17,
                                        color: Colors.grey,
                                      ),
                                    ],
                                  ),
                                  const Spacer(),
                                  Padding(
                                    padding: const EdgeInsets.symmetric(
                                      horizontal: 16,
                                    ),
                                    child: ProgressSection(
                                      progress: 46 / 60,
                                      bgColor: Color(0xFFF3E2FF),
                                    ),
                                  ),
                                  SizedBox(height: height * 0.02),
                                ],
                              ),
                            ),
                          ),
                          SizedBox(height: 8),
                          Row(
                            children: [
                              Spacer(),
                              Progressor(
                                label: 'Streaks',
                                value: 6 / 7,
                                description: '6 days',
                              ),
                              Spacer(),
                              Progressor(
                                label: 'Accuarcy',
                                value: 223 / 363,
                                description: '223/363',
                              ),
                              Spacer(),
                              Progressor(
                                label: 'XP',
                                value: 6 / 7,
                                description: '1223 ',
                              ),
                              Spacer(),
                            ],
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
          floatingActionButtonLocation: FloatingActionButtonLocation.endFloat,
          // ── body: CustomScrollView WITHOUT SliverAppBar ──
          body: CustomScrollView(
            controller: _scrollController,
            slivers: [
              SliverToBoxAdapter(
                // ← directly start with content
                child: Stack(
                  children: [
                    Positioned(
                      top: -60,
                      right: -60,
                      child: _Blob(
                        size: 320,
                        color: _C.tertiary.withOpacity(0.10),
                      ),
                    ),
                    Positioned(
                      top: 300,
                      left: -120,
                      child: _Blob(
                        size: 420,
                        color: _C.primary.withOpacity(0.05),
                      ),
                    ),
                    Column(
                      children: [
                        const SizedBox(height: 20),
                        _Header(),
                        const SizedBox(height: 32),
                        Padding(
                          padding: const EdgeInsets.symmetric(horizontal: 20),
                          child: GridView.builder(
                            shrinkWrap: true,
                            physics: const NeverScrollableScrollPhysics(),
                            gridDelegate:
                                SliverGridDelegateWithFixedCrossAxisCount(
                                  crossAxisCount:
                                      MediaQuery.of(context).size.width > 900
                                      ? 2
                                      : 1,
                                  mainAxisSpacing: 20,
                                  crossAxisSpacing: 20,
                                  childAspectRatio: 1.5,
                                ),
                            itemCount: _allCourses.length,
                            itemBuilder: (ctx, i) => CourseCard(
                              course: _allCourses[i],
                              onFavoriteToggle: (id, isFav) {
                                setState(() {
                                  final index = _allCourses.indexWhere(
                                    (c) => c.id == id,
                                  );
                                  if (index != -1) {
                                    _allCourses[index] = Course(
                                      id: _allCourses[index].id,
                                      title: _allCourses[index].title,
                                      instructor: _allCourses[index].instructor,
                                      imageUrl: _allCourses[index].imageUrl,
                                      action: _allCourses[index].action,
                                      isFavorite: isFav,
                                      progress: _allCourses[index].progress,
                                      badge: _allCourses[index].badge,
                                      badgeColor: _allCourses[index].badgeColor,
                                      buttonLabel:
                                          _allCourses[index].buttonLabel,
                                      buttonFilled:
                                          _allCourses[index].buttonFilled,
                                    );
                                  }
                                });
                              },
                            ),
                          ),
                        ),
                        const SizedBox(height: 30),
                      ],
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
        /*if (_isOpen)
          GestureDetector(
            onTap: () => setState(() => _isOpen = false), // tap to close
            child: BackdropFilter(
              filter: ImageFilter.blur(sigmaX: 4, sigmaY: 4),
              child: Container(color: Colors.black.withOpacity(0.2)),
            ),
          ),
        if (_isOpen)
          Align(
            alignment: Alignment.centerRight,
            child: FractionallySizedBox(
              widthFactor: 0.7, // ← 70% of screen width
              child: Container(
                color: Colors.white,
                child: Column(children: [/* your items */]),
              ),
            ),
          ),*/
      ],
    );
  }
}

class Progressor extends StatelessWidget {
  final String label;
  final double value;
  final String description;
  const Progressor({
    Key? key,
    required this.label,
    required this.value,
    required this.description,
  }) : super(key: key);

  @override
  Widget build(BuildContext context) {
    final size = MediaQuery.of(context).size;
    return Container(
      height: size.height * 0.16,
      width: size.width * 0.26,
      padding: EdgeInsets.all(6),
      decoration: BoxDecoration(
        color: Color.fromARGB(255, 219, 168, 255),
        borderRadius: BorderRadius.circular(10),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withOpacity(0.1),
            spreadRadius: 2,
            blurRadius: 4,
            offset: Offset(0, 2),
          ),
        ],
      ),
      child: Column(
        children: [
          MyText(
            text: label,
            size: size.height * 0.014,
            letterSpacing: 1.5,
            fontWeight: FontWeight.w600,
          ),
          SizedBox(height: size.height * 0.02),
          CircularProgressSection(
            progress: value,
            bgColor: Color(0xFFF3E2FF),
            color: Colors.purple,
            size: 40,
          ),
          SizedBox(height: size.height * 0.02),
          MyText(
            text: description,
            size: size.height * 0.016,
            letterSpacing: 1,
            fontWeight: FontWeight.w700,
          ),
        ],
      ),
    );
  }
}

// ─────────────────────────────────────────────
//  Header (title + search)
// ─────────────────────────────────────────────
class _Header extends StatelessWidget {
  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const MyText(text: 'Tip of the day'),
          const SizedBox(height: 6),
          Container(
          padding: EdgeInsets.all(4),
            width: double.infinity,
            decoration: BoxDecoration(
              boxShadow: [
                BoxShadow(
                  color: Colors.black.withOpacity(0.1),
                  spreadRadius: 2,
                  blurRadius: 4,
                  offset: Offset(0, 2),
                ),
              ],
              color: Color.fromARGB(255, 219, 168, 255),
              borderRadius: BorderRadius.circular(10),
            ),
            
            child: Text( style: TextStyle(fontSize: 18, color: Colors.black), 'Congratulations, you solved 5+3 perfectly. Unfortunately, the question was 9/5+3. PEMDAS called, it wants an apology.'),
          ),
          const SizedBox(height: 6),
          const MyText(text: 'Recent Course'),
          //const SizedBox(height: 200), //****************  here ********** */
          
        ],
      ),
    );
  }
}

// ─────────────────────────────────────────────
//  Button
// ─────────────────────────────────────────────
class CardButton extends StatelessWidget {
  const CardButton({required this.label, required this.filled});
  final String label;
  final bool filled;

  @override
  Widget build(BuildContext context) {
    final size = MediaQuery.of(context).size;
    return SizedBox(
      width: size.width * 0.8,
      height: size.height * 0.046,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 200),
        padding: const EdgeInsets.symmetric(vertical: 8),
        decoration: BoxDecoration(
          color: filled ? _C.primary : Colors.transparent,
          borderRadius: BorderRadius.circular(12),
          border: filled ? null : Border.all(color: _C.primary, width: 1.5),
        ),
        child: Text(
          label,
          textAlign: TextAlign.center,
          style: TextStyle(
            fontSize: 14,
            fontWeight: FontWeight.w800,
            color: filled ? Colors.white : _C.primary,
          ),
        ),
      ),
    );
  }
}

// ─────────────────────────────────────────────
//  Helpers
// ─────────────────────────────────────────────
class _Blob extends StatelessWidget {
  const _Blob({required this.size, required this.color});
  final double size;
  final Color color;

  @override
  Widget build(BuildContext context) => Container(
    width: size,
    height: size,
    decoration: BoxDecoration(shape: BoxShape.circle, color: color),
    child: BackdropFilter(
      filter: ImageFilter.blur(sigmaX: 80, sigmaY: 80),
      child: const SizedBox.expand(),
    ),
  );
}
