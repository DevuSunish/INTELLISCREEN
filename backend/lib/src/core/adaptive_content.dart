/// The short adaptive tests: practice that gets harder or easier with the
/// child's answers. They are separate from the screening. The questions are
/// NOT from the assessor's guide, and none of its items are used here, so
/// practising does not change a later screening.
library;

const List<String> adaptiveSkills = ['memory', 'sounds', 'reading', 'spelling'];
const int adaptiveLevels = 5;

/// Questions in one test.
const int adaptiveQuestions = 8;

/// Fewest digits of the memory test; each level adds one.
const int adaptiveFirstDigits = 2;

/// Where a child without earlier results starts.
int adaptiveStartForAge(String? ageGroup) => switch (ageGroup) {
      '8-10' => 2,
      '11-13' => 3,
      '14-15' => 4,
      _ => 1,
    };

/// Sound questions, easiest level first: what is asked, and the answer.
const List<List<(String, String)>> _sounds = [
  [
    ('Do "bee" and "tree" rhyme?', 'Yes'),
    ('Do "fox" and "box" rhyme?', 'Yes'),
    ('Do "cup" and "fish" rhyme?', 'No'),
    ('Do "hen" and "ten" rhyme?', 'Yes'),
    ('Do "bed" and "sock" rhyme?', 'No'),
    ('Do "moon" and "spoon" rhyme?', 'Yes'),
    ('Do "leg" and "nose" rhyme?', 'No'),
    ('Do "car" and "star" rhyme?', 'Yes'),
  ],
  [
    ('What is the first sound in "goat"?', '/g/'),
    ('What is the first sound in "nest"?', '/n/'),
    ('What is the first sound in "vest"?', '/v/'),
    ('What is the first sound in "jam"?', '/j/'),
    ('What is the last sound in "bag"?', '/g/'),
    ('What is the last sound in "leaf"?', '/f/'),
    ('What is the last sound in "drum"?', '/m/'),
    ('What is the last sound in "bus"?', '/s/'),
  ],
  [
    ('Put the sounds together: /p/ /e/ /g/', 'peg'),
    ('Put the sounds together: /w/ /i/ /g/', 'wig'),
    ('Put the sounds together: /f/ /l/ /a/ /g/', 'flag'),
    ('Put the sounds together: /s/ /p/ /o/ /t/', 'spot'),
    ('How many sounds are in "zip"?', '3'),
    ('How many sounds are in "nest"?', '4'),
    ('How many sounds are in "go"?', '2'),
    ('How many sounds are in "frog"?', '4'),
  ],
  [
    ('Say "farm" without the /f/ sound.', 'arm'),
    ('Say "bend" without the /b/ sound.', 'end'),
    ('Say "chair" without the /ch/ sound.', 'air'),
    ('Say "plate" without the /p/ sound.', 'late'),
    ('Say "seat" without the last sound.', 'sea'),
    ('Say "wind" without the last sound.', 'win'),
    ('Say "belt" without the last sound.', 'bell'),
    ('Say "snail" without the /s/ sound.', 'nail'),
  ],
  [
    ('Say "bat". Change /b/ to /m/.', 'mat'),
    ('Say "ship". Change /p/ to /n/.', 'shin'),
    ('Say "lock". Change /o/ to /i/.', 'lick'),
    ('Say "slip" without the /l/ sound.', 'sip'),
    ('Say "stack" without the /t/ sound.', 'sack'),
    ('Say "crab" without the /r/ sound.', 'cab'),
    ('Say "pots". Change /p/ to /d/.', 'dots'),
    ('Say "grin". Change /i/ to /ai/.', 'grain'),
  ],
];

/// Words to read aloud.
const List<List<String>> _reading = [
  ['up', 'pen', 'mud', 'hop', 'net', 'jug', 'fin', 'rat'],
  ['ship', 'chin', 'bath', 'clap', 'drum', 'nest', 'duck', 'swim'],
  ['train', 'cloud', 'sheep', 'night', 'smile', 'toast', 'brown', 'shout'],
  [
    'picture',
    'morning',
    'kitchen',
    'yellow',
    'thunder',
    'village',
    'question',
    'surprise',
  ],
  [
    'temperature',
    'necessary',
    'knowledge',
    'adventure',
    'environment',
    'mysterious',
    'opportunity',
    'photograph',
  ],
];

/// Words to write down, each with a sentence that makes the word clear.
const List<List<(String, String)>> _spelling = [
  [
    ('dog', 'The dog is asleep.'),
    ('sit', 'Please sit down.'),
    ('bus', 'We go by bus.'),
    ('top', 'It is on the top shelf.'),
    ('leg', 'My leg hurts.'),
    ('map', 'Look at the map.'),
    ('wet', 'The grass is wet.'),
    ('fun', 'The game was fun.'),
  ],
  [
    ('shop', 'We went to the shop.'),
    ('milk', 'I drink milk.'),
    ('jump', 'Can you jump?'),
    ('chip', 'I ate a chip.'),
    ('stop', 'The car must stop.'),
    ('hand', 'Hold my hand.'),
    ('fish', 'The fish can swim.'),
    ('back', 'Come back soon.'),
  ],
  [
    ('rain', 'The rain is cold.'),
    ('green', 'The leaf is green.'),
    ('light', 'Switch on the light.'),
    ('boat', 'The boat is on the lake.'),
    ('cake', 'We baked a cake.'),
    ('street', 'Our street is quiet.'),
    ('found', 'I found a coin.'),
    ('slide', 'We went down the slide.'),
  ],
  [
    ('friend', 'She is my friend.'),
    ('because', 'I stayed in because it rained.'),
    ('people', 'Many people came.'),
    ('garden', 'We play in the garden.'),
    ('school', 'I walk to school.'),
    ('happened', 'What happened next?'),
    ('bridge', 'We crossed the bridge.'),
    ('answer', 'I know the answer.'),
  ],
  [
    ('beautiful', 'What a beautiful view.'),
    ('separate', 'Keep them in separate boxes.'),
    ('believe', 'I believe you.'),
    ('rhythm', 'Clap to the rhythm.'),
    ('definitely', 'I will definitely come.'),
    ('island', 'They sailed to the island.'),
    ('government', 'The government made a new law.'),
    ('received', 'I received a letter.'),
  ],
];

/// The questions of one skill, one list per level. Memory has none: the app
/// makes a new number each time, so it is never learned by heart.
List<List<Map<String, String>>> adaptiveBank(String skill) => switch (skill) {
      'sounds' => [
          for (final level in _sounds)
            [
              for (final (ask, answer) in level) {'ask': ask, 'answer': answer},
            ],
        ],
      'reading' => [
          for (final level in _reading)
            [
              for (final word in level) {'ask': word, 'answer': word},
            ],
        ],
      'spelling' => [
          for (final level in _spelling)
            [
              for (final (word, sentence) in level)
                {'ask': sentence, 'answer': word},
            ],
        ],
      _ => const [],
    };

/// The level after each answer: two right in a row go one level up, one wrong
/// goes one level down. The app follows the same rule while testing; the
/// server repeats it, so a saved level always matches its answers.
///
/// [answers] must hold the level each question was asked at. Returns the level
/// to continue with next time, or null if the levels do not follow the rule.
int? adaptiveEndLevel(int start, List<(int, bool)> answers) {
  var level = start;
  var row = 0;
  for (final (asked, correct) in answers) {
    if (asked != level) return null;
    if (!correct) {
      row = 0;
      if (level > 1) level--;
    } else if (++row == 2) {
      row = 0;
      if (level < adaptiveLevels) level++;
    }
  }
  return level;
}
