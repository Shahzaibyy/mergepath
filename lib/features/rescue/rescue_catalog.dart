/// The Rescue Adventure: a storm has flooded the kingdom. Each area is a
/// chapter of the story with characters to save. Areas open with stars
/// from the level map (so progress there means progress here); each rescue
/// costs coins. Saving everyone in an area pays a chest and the story moves
/// on to the next one.
///
/// Pure data, no Flutter: the screen draws it, tests check the maths.
library;

/// One character to save.
class RescueTask {
  const RescueTask({
    required this.id,
    required this.emoji,
    required this.name,
    required this.need,
    required this.thanks,
    required this.cost,
    this.item,
  });

  final String id;

  /// The character (drawn with the system emoji font, fully offline).
  final String emoji;
  final String name;

  /// What they need, shown on the button ("Stuck on the roof").
  final String need;

  /// Their line once saved.
  final String thanks;
  final int cost;

  /// Optional item art for feeding tasks (an asset in assets/images/).
  final String? item;
}

class RescueArea {
  const RescueArea({
    required this.id,
    required this.name,
    required this.emoji,
    required this.starsToUnlock,
    required this.intro,
    required this.outro,
    required this.chestCoins,
    required this.skyTop,
    required this.skyBottom,
    required this.ground,
    required this.tasks,
  });

  final String id;
  final String name;
  final String emoji;

  /// Total level-map stars that open this area.
  final int starsToUnlock;

  /// Story text before the first rescue and after the last.
  final String intro;
  final String outro;

  /// Chest paid when everyone here is saved.
  final int chestCoins;

  /// Scene colours (ARGB).
  final int skyTop;
  final int skyBottom;
  final int ground;
  final List<RescueTask> tasks;

  int get totalCost => tasks.fold(0, (s, t) => s + t.cost);
}

abstract final class RescueCatalog {
  static const areas = [
    RescueArea(
      id: 'meadow',
      name: 'Rainy Meadow',
      emoji: '🌧️',
      starsToUnlock: 0,
      intro:
          'A storm hit the kingdom overnight. The meadow is flooding and '
          'the little ones are stranded. Win levels, earn coins, and '
          'bring them to the shelter!',
      outro:
          'Everyone in the meadow is safe and dry. But smoke is rising '
          'from the village... they need food!',
      chestCoins: 120,
      skyTop: 0xFF5B6C8F,
      skyBottom: 0xFF9DB4D3,
      ground: 0xFF6BAF5B,
      tasks: [
        RescueTask(
          id: 'kitten',
          emoji: '🐱',
          name: 'Kitten',
          need: 'Stuck on a fence post',
          thanks: 'Mew! Warm and dry at last.',
          cost: 60,
        ),
        RescueTask(
          id: 'puppy',
          emoji: '🐶',
          name: 'Puppy',
          need: 'Paddling in the flood',
          thanks: 'Woof woof! Best rescuer ever!',
          cost: 80,
        ),
        RescueTask(
          id: 'ducklings',
          emoji: '🐥',
          name: 'Ducklings',
          need: 'Lost their mother',
          thanks: 'Peep peep! The family is together again.',
          cost: 100,
        ),
        RescueTask(
          id: 'bunny',
          emoji: '🐰',
          name: 'Bunny',
          need: 'Burrow full of water',
          thanks: 'A new dry burrow! Thank you!',
          cost: 120,
        ),
      ],
    ),
    RescueArea(
      id: 'village',
      name: 'Hungry Village',
      emoji: '🏘️',
      starsToUnlock: 12,
      intro:
          'The river washed away the village market. Families are hungry '
          'and the animals have nowhere to go. Bring food and help!',
      outro:
          'Full bellies and warm homes. The villagers say a strange cry '
          'echoes from the misty forest...',
      chestCoins: 200,
      skyTop: 0xFF6F7FA0,
      skyBottom: 0xFFC2CCE0,
      ground: 0xFF9C7A54,
      tasks: [
        RescueTask(
          id: 'grandma',
          emoji: '👵',
          name: 'Grandma',
          need: 'Needs fresh bread',
          thanks: 'Bless you, dear! Bread for the whole street.',
          cost: 150,
          item: 'assets/images/bread.png',
        ),
        RescueTask(
          id: 'kids',
          emoji: '🧒',
          name: 'The Kids',
          need: 'Hungry for apples',
          thanks: 'Crunchy apples! Yay!',
          cost: 180,
          item: 'assets/images/apple.png',
        ),
        RescueTask(
          id: 'cow',
          emoji: '🐄',
          name: 'Daisy the Cow',
          need: 'Barn roof blew away',
          thanks: 'Moo! A dry barn and fresh carrots.',
          cost: 210,
          item: 'assets/images/carrot.png',
        ),
        RescueTask(
          id: 'mouse',
          emoji: '🐭',
          name: 'Market Mouse',
          need: 'Lost the cheese stall',
          thanks: 'Squeak! The cheese stall is open again.',
          cost: 240,
          item: 'assets/images/cheese.png',
        ),
      ],
    ),
    RescueArea(
      id: 'forest',
      name: 'Misty Forest',
      emoji: '🌲',
      starsToUnlock: 30,
      intro:
          'Fallen trees block the forest paths. The woodland animals are '
          'trapped in the mist. Clear the way!',
      outro:
          'The forest is singing again. And on the mountain, something '
          'big is crying for help...',
      chestCoins: 300,
      skyTop: 0xFF4A6158,
      skyBottom: 0xFF9DB8A8,
      ground: 0xFF3E7D4E,
      tasks: [
        RescueTask(
          id: 'fox',
          emoji: '🦊',
          name: 'Fox Cub',
          need: 'Trapped under a branch',
          thanks: 'Free! I will guard the forest for you.',
          cost: 280,
        ),
        RescueTask(
          id: 'owl',
          emoji: '🦉',
          name: 'Owl',
          need: 'Nest knocked down',
          thanks: 'Hoo! A brand new nest. Wise choice.',
          cost: 320,
        ),
        RescueTask(
          id: 'deer',
          emoji: '🦌',
          name: 'Fawn',
          need: 'Lost in the mist',
          thanks: 'Mum found me! Thank you!',
          cost: 360,
        ),
        RescueTask(
          id: 'bear',
          emoji: '🐻',
          name: 'Bear Cub',
          need: 'Stuck in the river',
          thanks: 'Big bear hug for you!',
          cost: 400,
        ),
      ],
    ),
    RescueArea(
      id: 'peak',
      name: 'Dragon Peak',
      emoji: '🏔️',
      starsToUnlock: 55,
      intro:
          'Lightning cracked the mountain and the dragon nest is in danger. '
          'Only a true Kingtile champion can save the baby dragon!',
      outro:
          'The baby dragon is safe and the storm is over. The whole '
          'kingdom cheers your name. Long live the Kingtile!',
      chestCoins: 600,
      skyTop: 0xFF3B2A4F,
      skyBottom: 0xFFB06A6A,
      ground: 0xFF6E5A58,
      tasks: [
        RescueTask(
          id: 'goat',
          emoji: '🐐',
          name: 'Mountain Goat',
          need: 'Stranded on a ledge',
          thanks: 'Baa! Solid ground again.',
          cost: 450,
        ),
        RescueTask(
          id: 'eagle',
          emoji: '🦅',
          name: 'Eagle',
          need: 'Wing caught in a storm',
          thanks: 'I can fly again! I will watch the skies.',
          cost: 500,
        ),
        RescueTask(
          id: 'egg',
          emoji: '🥚',
          name: 'Dragon Egg',
          need: 'Rolling off the cliff',
          thanks: 'Caught it! The egg is starting to glow...',
          cost: 550,
        ),
        RescueTask(
          id: 'dragon',
          emoji: '🐉',
          name: 'Baby Dragon',
          need: 'Just hatched in the storm',
          thanks: 'RAWR! The baby dragon will never forget you.',
          cost: 600,
        ),
      ],
    ),
  ];

  static RescueArea area(String id) => areas.firstWhere((a) => a.id == id);

  static int get taskCount => areas.fold(0, (s, a) => s + a.tasks.length);
}
