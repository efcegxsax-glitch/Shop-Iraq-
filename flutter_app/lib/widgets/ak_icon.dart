import 'package:material_ui/material_ui.dart';

/// The name is the asset key. Keep the original Material glyph for loading,
/// accessibility tools and platforms that cannot decode an image.
enum AkArt {
  news(Icons.newspaper_outlined),
  results(Icons.bar_chart_rounded),
  home(Icons.home_rounded),
  exams(Icons.assignment_turned_in_outlined),
  more(Icons.grid_view_rounded),
  schools(Icons.domain_outlined),
  scholarships(Icons.school_outlined),
  timetable(Icons.calendar_month_outlined),
  holidays(Icons.beach_access_outlined),
  admission(Icons.school_rounded),
  bell(Icons.notifications_none_rounded),
  search(Icons.search),
  announcement(Icons.campaign_outlined),
  agenda(Icons.calendar_today_rounded),
  profile(Icons.person_rounded),

  mySchedule(Icons.calendar_view_week_rounded),
  weekPlan(Icons.event_note_rounded),
  tasks(Icons.checklist_rounded),
  books(Icons.library_books_rounded),
  notes(Icons.draw_rounded),
  mistakes(Icons.rule_rounded),
  flashcards(Icons.style_rounded),
  progress(Icons.insights_rounded),
  month(Icons.calendar_month_rounded),
  admissionCalculator(Icons.calculate_outlined),
  calm(Icons.self_improvement_rounded),

  train(Icons.train_rounded),
  lightUp(Icons.nightlight_round),
  shanasheel(Icons.home_work_rounded),
  myRoom(Icons.weekend_rounded),
  baghdadRain(Icons.thunderstorm_rounded),
  stormWindow(Icons.air_rounded),
  harvest(Icons.grass_rounded),
  compass(Icons.explore_rounded),
  timer(Icons.timer_rounded),
  focus(Icons.phonelink_erase_rounded),

  tutor(Icons.auto_awesome_rounded),
  quiz(Icons.quiz_rounded),
  summary(Icons.summarize_rounded),
  teachers(Icons.smart_display_rounded),
  video(Icons.ondemand_video_rounded),
  biology(Icons.biotech_rounded),
  physics(Icons.science_rounded),

  studyRoom(Icons.groups_2_rounded),
  twin(Icons.people_alt_rounded),
  gathering(Icons.view_in_ar_rounded),
  rooms(Icons.meeting_room_rounded),
  watchTogether(Icons.live_tv_rounded),
  hall(Icons.local_fire_department_rounded),
  duel(Icons.bolt_rounded),
  studyPlaces(Icons.local_library_rounded),

  messages(Icons.chat_rounded),
  friends(Icons.person_add_alt_1_rounded),
  forum(Icons.forum_rounded),
  vent(Icons.favorite_rounded),
  ideas(Icons.tips_and_updates_rounded),
  polls(Icons.how_to_vote_rounded),
  studentMap(Icons.map_rounded),
  dreams(Icons.nights_stay_rounded),
  invite(Icons.campaign_rounded),
  moderator(Icons.verified_user_rounded),

  podium(Icons.leaderboard_rounded),
  challenges(Icons.emoji_events_rounded),
  teamDuel(Icons.sports_kabaddi_rounded),
  wheel(Icons.casino_rounded),
  auction(Icons.gavel_rounded),
  seedling(Icons.park_rounded),
  forest(Icons.forest_rounded),
  teams(Icons.shield_rounded),
  flight(Icons.flight_takeoff_rounded),
  mascot(Icons.pets_rounded),

  wallet(Icons.account_balance_wallet_rounded),
  gem(Icons.diamond_rounded),
  gift(Icons.card_giftcard_rounded),
  store(Icons.storefront_rounded),
  studentMarket(Icons.local_mall_rounded),
  premium(Icons.workspace_premium_rounded),
  expenses(Icons.savings_rounded),

  faith(Icons.brightness_3_rounded),
  nutrition(Icons.restaurant_rounded),
  timeSpent(Icons.hourglass_bottom_rounded),
  family(Icons.family_restroom_rounded),

  play(Icons.play_arrow_rounded),
  pause(Icons.pause_rounded),
  stop(Icons.stop_rounded),
  restart(Icons.replay_rounded),
  sound(Icons.volume_up_rounded),
  mute(Icons.volume_off_rounded),
  tune(Icons.tune_rounded),
  settings(Icons.settings_outlined),
  bookmark(Icons.bookmark),
  share(Icons.share_rounded),
  download(Icons.download_rounded),
  edit(Icons.edit_outlined),
  add(Icons.add_rounded),
  check(Icons.check_rounded),
  close(Icons.close_rounded),
  delete(Icons.delete_outline_rounded),
  camera(Icons.photo_camera_outlined),
  mic(Icons.mic),
  attachment(Icons.attach_file),
  send(Icons.send_rounded),
  rescue(Icons.alarm_on_rounded),
  backlog(Icons.stacked_bar_chart_rounded),
  city(Icons.location_city_rounded),
  chest(Icons.inventory_2_rounded),
  island(Icons.holiday_village_rounded);

  const AkArt(this.fallback);
  final IconData fallback;

  String get asset => 'assets/icons/$name.webp';
}

/// Use explicit artwork for destinations (a cap can mean different things).
/// Existing action buttons can continue to switch their IconData at runtime.
class AkIcon extends Icon {
  const AkIcon(
    super.icon, {
    super.key,
    super.size,
    super.color,
    super.semanticLabel,
    super.textDirection,
    super.shadows,
  }) : artwork = null;

  AkIcon.art(
    AkArt art, {
    super.key,
    super.size,
    super.color,
    super.semanticLabel,
  }) : artwork = art,
       super(art.fallback);

  final AkArt? artwork;

  static final _byIcon = <IconData, AkArt>{
    for (final art in AkArt.values) art.fallback: art,
    Icons.school_rounded: AkArt.scholarships,
    Icons.notifications_none: AkArt.bell,
    Icons.notifications_active: AkArt.bell,
    Icons.notifications_active_rounded: AkArt.bell,
    Icons.notifications_active_outlined: AkArt.bell,
    Icons.search_rounded: AkArt.search,
    Icons.campaign_rounded: AkArt.announcement,
    Icons.person: AkArt.profile,
    Icons.person_outline: AkArt.profile,
    Icons.person_outline_rounded: AkArt.profile,
    Icons.checklist: AkArt.tasks,
    Icons.thunderstorm_outlined: AkArt.baghdadRain,
    Icons.timer_outlined: AkArt.timer,
    Icons.center_focus_strong: AkArt.focus,
    Icons.center_focus_strong_rounded: AkArt.focus,
    Icons.phonelink_erase: AkArt.focus,
    Icons.quiz_outlined: AkArt.quiz,
    Icons.chat: AkArt.messages,
    Icons.chat_outlined: AkArt.messages,
    Icons.chat_bubble_rounded: AkArt.messages,
    Icons.chat_bubble_outline_rounded: AkArt.messages,
    Icons.chat_bubble_outline: AkArt.messages,
    Icons.groups_rounded: AkArt.friends,
    Icons.groups: AkArt.friends,
    Icons.groups_outlined: AkArt.friends,
    Icons.groups_2_rounded: AkArt.friends,
    Icons.emoji_events_outlined: AkArt.challenges,
    Icons.emoji_events: AkArt.challenges,
    Icons.flight_rounded: AkArt.flight,
    Icons.account_balance_wallet_outlined: AkArt.wallet,
    Icons.diamond: AkArt.gem,
    Icons.diamond_outlined: AkArt.gem,
    Icons.card_giftcard: AkArt.gift,
    Icons.storefront_outlined: AkArt.store,
    Icons.workspace_premium: AkArt.premium,
    Icons.play_arrow: AkArt.play,
    Icons.play_circle_rounded: AkArt.play,
    Icons.stop: AkArt.stop,
    Icons.replay: AkArt.restart,
    Icons.restart_alt: AkArt.restart,
    Icons.restart_alt_rounded: AkArt.restart,
    Icons.volume_up: AkArt.sound,
    Icons.volume_off: AkArt.mute,
    Icons.volume_off_outlined: AkArt.mute,
    Icons.tune: AkArt.tune,
    Icons.bookmark_rounded: AkArt.bookmark,
    Icons.share: AkArt.share,
    Icons.share_outlined: AkArt.share,
    Icons.ios_share_rounded: AkArt.share,
    Icons.download: AkArt.download,
    Icons.download_outlined: AkArt.download,
    Icons.edit_rounded: AkArt.edit,
    Icons.edit_note: AkArt.edit,
    Icons.edit_note_rounded: AkArt.edit,
    Icons.edit_square: AkArt.edit,
    Icons.add: AkArt.add,
    Icons.add_circle_outline: AkArt.add,
    Icons.add_circle_outline_rounded: AkArt.add,
    Icons.check: AkArt.check,
    Icons.close: AkArt.close,
    Icons.delete_outline: AkArt.delete,
    Icons.photo_camera_rounded: AkArt.camera,
    Icons.camera_alt_outlined: AkArt.camera,
    Icons.mic_none: AkArt.mic,
    Icons.mic_rounded: AkArt.mic,
    Icons.attachment: AkArt.attachment,
    Icons.send: AkArt.send,
    Icons.send_outlined: AkArt.send,
  };

  @override
  Widget build(BuildContext context) {
    final art = artwork ?? _byIcon[icon];
    if (art == null) return super.build(context);

    final theme = IconTheme.of(context);
    final side = size ?? theme.size ?? 24;
    final fg = color ?? theme.color;
    final alpha = ((theme.opacity ?? 1.0) * (fg?.a ?? 1.0))
        .clamp(0.0, 1.0)
        .toDouble();
    // Unfilled bookmarks keep their outline. Light controls need contrast.
    final light =
        artwork == null && fg != null && fg.r > .85 && fg.g > .8 && fg.b > .7;
    final image = Image.asset(
      art.asset,
      width: side,
      height: side,
      fit: BoxFit.contain,
      filterQuality: FilterQuality.medium,
      excludeFromSemantics: true,
      errorBuilder: (context, error, stack) => Icon(
        icon,
        size: side,
        color: light ? const Color(0xFF154A2F) : color,
      ),
    );
    Widget child = light
        ? DecoratedBox(
            decoration: const BoxDecoration(
              shape: BoxShape.circle,
              color: Colors.white,
            ),
            child: Padding(padding: EdgeInsets.all(side * .11), child: image),
          )
        : image;
    if (shadows case final glow?) {
      child = DecoratedBox(
        decoration: BoxDecoration(
          shape: BoxShape.circle,
          boxShadow: [
            for (final shadow in glow)
              BoxShadow(
                color: shadow.color,
                blurRadius: shadow.blurRadius,
                offset: shadow.offset,
              ),
          ],
        ),
        child: child,
      );
    }
    if (alpha < 1) child = Opacity(opacity: alpha, child: child);
    return Semantics(
      label: semanticLabel,
      textDirection: textDirection,
      excludeSemantics: true,
      child: SizedBox.square(
        dimension: side,
        child: Center(
          child: art == AkArt.city
              ? ClipRRect(
                  borderRadius: BorderRadius.circular(side * .25),
                  child: child,
                )
              : child,
        ),
      ),
    );
  }
}
