// GENERATED from app/assessment_content.py by a one-off script. Do not edit by
// hand: the questions, passages and expected answers are transcribed from the
// Assessor Question Reference Guide (Protocol v2.1). Change them only with an
// updated protocol, in both backends.
//
// ignore_for_file: lines_longer_than_80_chars
library;

import 'content_session2.dart';

const List<String> ageGroups = ['5-7', '8-10', '11-13', '14-15'];
const String session1 = 'S01';
const String session2Id = 'S02';
const List<String> sessions = [session1, session2Id];

/// Condition of the Session 2 number sequences: repeated in reverse order.
const String backward = 'BACKWARD';

/// Phonological item types.
const String multipleChoice = 'multiple_choice';
const String openItem = 'open';

/// Activities whose completion requires an audio recording.
const List<String> recordedActivities = ['reading', 'ran'];

/// Content of Session 1 for one age group, in the shape the app renders.
Map<String, Object?> session1Content(String ageGroup) {
  final content = _session1[ageGroup];
  if (content == null) {
    throw ArgumentError.value(ageGroup, 'ageGroup', 'Unknown age group');
  }
  return content;
}

/// Content of either session for one age group.
Map<String, Object?> sessionContent(
  String ageGroup, [
  String session = session1,
]) =>
    session == session2Id ? session2[ageGroup]! : session1Content(ageGroup);

/// Phonological items of an age group, keyed by item id.
Map<String, Map<String, Object?>> phonologicalItems(
  String ageGroup, [
  String session = session1,
]) {
  final phonological =
      sessionContent(ageGroup, session)['phonological'] as Map;
  return {
    for (final section in phonological['sections'] as List)
      for (final item in (section as Map)['items'] as List)
        (item as Map)['id'] as String: Map<String, Object?>.from(item),
  };
}

/// Digit-recall trials: item id -> the correct answer, e.g.
/// `MEM_5-7_S01_L1_T1` -> `47`, and `74` in Session 2, where the child says
/// them backwards. The app builds the same ids.
Map<String, String> memoryTrials(
  String ageGroup, [
  String session = session1,
]) {
  final content = sessionContent(ageGroup, session);
  final reversed = (content['memory'] as Map)['condition'] == backward;
  final prefix = 'MEM_${content['age_group']}_${content['session']}';
  final levels = (content['memory'] as Map)['levels'] as List;
  return {
    for (final (l, level) in levels.indexed)
      for (final (t, trial) in ((level as Map)['trials'] as List).indexed)
        '${prefix}_L${l + 1}_T${t + 1}': 
            (reversed ? (trial as List).reversed : trial as List).join(),
  };
}

/// Timed items (handwriting copy/dictation, RAN grid) -> their activity key.
Map<String, String> timedItemIds(
  String ageGroup, [
  String session = session1,
]) {
  final content = sessionContent(ageGroup, session);
  final handwriting = content['handwriting'] as Map;
  return {
    (handwriting['copy'] as Map)['id'] as String: 'handwriting',
    (handwriting['dictation'] as Map)['id'] as String: 'handwriting',
    (content['ran'] as Map)['id'] as String: 'ran',
  };
}

const Map<String, Map<String, Object?>> _session1 = {
  '5-7': {
    'age_group': '5-7',
    'session': 'S01',
    'handwriting': {
      'intro_script':
          'You will now complete some writing tasks. Please work as you normally do.',
      'copy': {
        'id': 'HW_5-7_S01_COPY',
        'script':
            'Please copy the text exactly as it is written. Take the time you need and use your usual handwriting.',
        'text': 'The little bird sat on a tree.',
      },
      'dictation': {
        'id': 'HW_5-7_S01_DICT',
        'script': 'A sentence will be read aloud to you. Please listen carefully and write it down.',
        'note': 'The sentence may be repeated as many times as needed.',
        'text': 'The boy has a red ball.',
      },
    },
    'reading': {
      'id': 'R_5-7_S01',
      'script': 'Please read this passage aloud. Try to read it naturally.',
      'title': 'The Little Cat',
      'passage':
          'Mia has a little cat. The cat is white and soft. It likes to play with a red ball.',
    },
    'phonological': {
      'sections': [
        {
          'title': 'Rhyme Recognition',
          'items': [
            {
              'number': 1,
              'type': 'multiple_choice',
              'question': 'Which word rhymes with cat?',
              'options': [
                {
                  'key': 'A',
                  'text': 'Sun',
                },
                {
                  'key': 'B',
                  'text': 'Hat',
                },
                {
                  'key': 'C',
                  'text': 'Dog',
                },
                {
                  'key': 'D',
                  'text': 'Pen',
                },
              ],
              'expected': 'Hat',
              'id': 'PA_5-7_S01_Q1',
            },
            {
              'number': 2,
              'type': 'multiple_choice',
              'question': 'Which word rhymes with cake?',
              'options': [
                {
                  'key': 'A',
                  'text': 'Ball',
                },
                {
                  'key': 'B',
                  'text': 'Make',
                },
                {
                  'key': 'C',
                  'text': 'Fish',
                },
                {
                  'key': 'D',
                  'text': 'Run',
                },
              ],
              'expected': 'Make',
              'id': 'PA_5-7_S01_Q2',
            },
          ],
        },
        {
          'title': 'Beginning Sound',
          'items': [
            {
              'number': 3,
              'type': 'multiple_choice',
              'question': 'Which word starts with the same sound as ball?',
              'options': [
                {
                  'key': 'A',
                  'text': 'Boy',
                },
                {
                  'key': 'B',
                  'text': 'Cat',
                },
                {
                  'key': 'C',
                  'text': 'Sun',
                },
                {
                  'key': 'D',
                  'text': 'Fish',
                },
              ],
              'expected': 'Boy',
              'id': 'PA_5-7_S01_Q3',
            },
            {
              'number': 4,
              'type': 'open',
              'question': 'What is the first sound in sun?',
              'expected': '/s/',
              'id': 'PA_5-7_S01_Q4',
            },
          ],
        },
        {
          'title': 'Sound Blending',
          'items': [
            {
              'number': 5,
              'type': 'open',
              'question': 'Say: /c/ + /a/ + /t/',
              'expected': 'cat',
              'id': 'PA_5-7_S01_Q5',
            },
            {
              'number': 6,
              'type': 'open',
              'question': 'Say: /d/ + /o/ + /g/',
              'expected': 'dog',
              'id': 'PA_5-7_S01_Q6',
            },
          ],
        },
        {
          'title': 'Phoneme Identification',
          'items': [
            {
              'number': 7,
              'type': 'open',
              'question': 'What is the last sound in map?',
              'expected': '/p/',
              'id': 'PA_5-7_S01_Q7',
            },
            {
              'number': 8,
              'type': 'open',
              'question': 'What sound do fish and fan have at the beginning?',
              'expected': '/f/',
              'id': 'PA_5-7_S01_Q8',
            },
          ],
        },
      ],
    },
    'ran': {
      'id': 'RAN_5-7_S01_OBJECTS_5x3_V2',
      'script':
          'Look at the items and name them from left to right as quickly and accurately as you can.',
      'go_script': 'Ready? Go.',
      'rows': [
        [
          {
            'label': 'ball',
            'symbol': '⚽',
          },
          {
            'label': 'apple',
            'symbol': '🍎',
          },
          {
            'label': 'dog',
            'symbol': '🐶',
          },
          {
            'label': 'cat',
            'symbol': '🐱',
          },
          {
            'label': 'sun',
            'symbol': '☀️',
          },
        ],
        [
          {
            'label': 'dog',
            'symbol': '🐶',
          },
          {
            'label': 'cat',
            'symbol': '🐱',
          },
          {
            'label': 'sun',
            'symbol': '☀️',
          },
          {
            'label': 'apple',
            'symbol': '🍎',
          },
          {
            'label': 'ball',
            'symbol': '⚽',
          },
        ],
        [
          {
            'label': 'apple',
            'symbol': '🍎',
          },
          {
            'label': 'sun',
            'symbol': '☀️',
          },
          {
            'label': 'ball',
            'symbol': '⚽',
          },
          {
            'label': 'dog',
            'symbol': '🐶',
          },
          {
            'label': 'cat',
            'symbol': '🐱',
          },
        ],
      ],
    },
    'memory': {
      'condition': 'FORWARD',
      'script':
          'I will say some numbers. Say them back to me in the same order.',
      'levels': [
        {
          'label': 'Level 1 (2 digits)',
          'trials': [
            [4, 7],
            [2, 8],
            [5, 1],
          ],
        },
        {
          'label': 'Level 2 (3 digits)',
          'trials': [
            [3, 6, 2],
            [7, 4, 9],
            [5, 2, 8],
          ],
        },
        {
          'label': 'Level 3 (4 digits)',
          'trials': [
            [4, 1, 7, 3],
            [8, 2, 5, 9],
          ],
        },
      ],
    },
  },
  '8-10': {
    'age_group': '8-10',
    'session': 'S01',
    'handwriting': {
      'intro_script':
          'You will now complete some writing tasks. Please work as you normally do.',
      'copy': {
        'id': 'HW_8-10_S01_COPY',
        'script':
            'Please copy the text exactly as it is written. Take the time you need and use your usual handwriting.',
        'text':
            'On Saturday morning, Rahul went to the park with his sister. They saw many birds near the pond and played under a large tree.',
      },
      'dictation': {
        'id': 'HW_8-10_S01_DICT',
        'script': 'A sentence will be read aloud to you. Please listen carefully and write it down.',
        'note': 'The sentence may be repeated as many times as needed.',
        'text':
            'The boy helped his teacher clean the classroom along with his friends.',
      },
    },
    'reading': {
      'id': 'R_8-10_S01',
      'script': 'Please read this passage aloud. Try to read it naturally.',
      'title': 'The School Garden',
      'passage':
          'Our school has a small garden. The students water the plants every morning. There are roses, sunflowers, and tomato plants. Everyone was excited.',
    },
    'phonological': {
      'sections': [
        {
          'title': 'Rhyme',
          'items': [
            {
              'number': 1,
              'type': 'multiple_choice',
              'question': 'Which word rhymes with light?',
              'options': [
                {
                  'key': 'A',
                  'text': 'Late',
                },
                {
                  'key': 'B',
                  'text': 'Night',
                },
                {
                  'key': 'C',
                  'text': 'Lot',
                },
                {
                  'key': 'D',
                  'text': 'Let',
                },
              ],
              'expected': 'Night',
              'id': 'PA_8-10_S01_Q1',
            },
            {
              'number': 2,
              'type': 'multiple_choice',
              'question': 'Which pair rhymes?',
              'options': [
                {
                  'key': 'A',
                  'text': 'Book – Back',
                },
                {
                  'key': 'B',
                  'text': 'Train – Brain',
                },
                {
                  'key': 'C',
                  'text': 'Cat – Cup',
                },
                {
                  'key': 'D',
                  'text': 'Fish – Fan',
                },
              ],
              'expected': 'Train – Brain',
              'id': 'PA_8-10_S01_Q2',
            },
          ],
        },
        {
          'title': 'Phoneme Blending',
          'items': [
            {
              'number': 3,
              'type': 'open',
              'question': '/sh/ + /i/ + /p/',
              'expected': 'SHIP',
              'id': 'PA_8-10_S01_Q3',
            },
            {
              'number': 4,
              'type': 'open',
              'question': '/b/ + /l/ + /a/ + /k/',
              'expected': 'BLACK',
              'id': 'PA_8-10_S01_Q4',
            },
          ],
        },
        {
          'title': 'Phoneme Deletion',
          'items': [
            {
              'number': 5,
              'type': 'open',
              'question': 'Say cat without /k/.',
              'expected': 'at',
              'id': 'PA_8-10_S01_Q5',
            },
            {
              'number': 6,
              'type': 'open',
              'question': 'Say plane without /p/.',
              'expected': 'lane',
              'id': 'PA_8-10_S01_Q6',
            },
          ],
        },
        {
          'title': 'Sound Substitution',
          'items': [
            {
              'number': 7,
              'type': 'open',
              'question': 'Change /m/ in mat to /s/.',
              'expected': 'sat',
              'id': 'PA_8-10_S01_Q7',
            },
            {
              'number': 8,
              'type': 'open',
              'question': 'Change /c/ in cat to /h/.',
              'expected': 'hat',
              'id': 'PA_8-10_S01_Q8',
            },
          ],
        },
      ],
    },
    'ran': {
      'id': 'RAN_8-10_S01_NUMBERS_5x3_V2',
      'script':
          'Look at the items and name them from left to right as quickly and accurately as you can.',
      'go_script': 'Ready? Go.',
      'rows': [
        [
          {
            'label': '9',
          },
          {
            'label': '4',
          },
          {
            'label': '2',
          },
          {
            'label': '6',
          },
          {
            'label': '7',
          },
        ],
        [
          {
            'label': '6',
          },
          {
            'label': '9',
          },
          {
            'label': '4',
          },
          {
            'label': '7',
          },
          {
            'label': '2',
          },
        ],
        [
          {
            'label': '7',
          },
          {
            'label': '2',
          },
          {
            'label': '9',
          },
          {
            'label': '4',
          },
          {
            'label': '6',
          },
        ],
      ],
    },
    'memory': {
      'condition': 'FORWARD',
      'script':
          'I will say some numbers. Say them back to me in the same order.',
      'levels': [
        {
          'label': '3 digits',
          'trials': [
            [4, 8, 2],
            [7, 1, 5],
            [3, 9, 6],
          ],
        },
        {
          'label': '4 digits',
          'trials': [
            [5, 2, 8, 4],
            [7, 3, 1, 9],
            [6, 4, 9, 2],
          ],
        },
        {
          'label': '5 digits',
          'trials': [
            [3, 8, 1, 6, 4],
            [9, 2, 5, 7, 3],
          ],
        },
        {
          'label': '6 digits',
          'trials': [
            [4, 7, 2, 9, 1, 5],
            [8, 3, 6, 1, 4, 7],
          ],
        },
      ],
    },
  },
  '11-13': {
    'age_group': '11-13',
    'session': 'S01',
    'handwriting': {
      'intro_script':
          'You will now complete some writing tasks. Please work as you normally do.',
      'copy': {
        'id': 'HW_11-13_S01_COPY',
        'script':
            'Please copy the text exactly as it is written. Take the time you need and use your usual handwriting.',
        'text':
            'Technology has changed the way people communicate, learn, and work. Although digital devices are useful, strong reading and writing skills remain important because they help people express ideas clearly and understand information effectively.',
      },
      'dictation': {
        'id': 'HW_11-13_S01_DICT',
        'script': 'A sentence will be read aloud to you. Please listen carefully and write it down.',
        'note': 'The sentence may be repeated as many times as needed.',
        'text': 'The children visited the museum during their school trip.',
      },
    },
    'reading': {
      'id': 'R_11-13_S01',
      'script': 'Please read this passage aloud. Try to read it naturally.',
      'title': 'Reading',
      'passage':
          'Reading helps us learn new things and understand different ideas. It can improve our vocabulary and help us express our thoughts clearly. Reading regularly also makes it easier to understand difficult texts and unfamiliar words.',
    },
    'phonological': {
      'sections': [
        {
          'title': 'Deletion',
          'items': [
            {
              'number': 1,
              'type': 'open',
              'question': 'smile without /s/',
              'expected': 'mile',
              'id': 'PA_11-13_S01_Q1',
            },
            {
              'number': 2,
              'type': 'open',
              'question': 'plant without /p/',
              'expected': 'lant',
              'note': 'Verbatim protocol response',
              'id': 'PA_11-13_S01_Q2',
            },
          ],
        },
        {
          'title': 'Substitution',
          'items': [
            {
              'number': 3,
              'type': 'open',
              'question': 'Change /k/ in coat to /g/.',
              'expected': 'goat',
              'id': 'PA_11-13_S01_Q3',
            },
            {
              'number': 4,
              'type': 'open',
              'question': 'Change /t/ in time to /d/.',
              'expected': 'dime',
              'id': 'PA_11-13_S01_Q4',
            },
          ],
        },
        {
          'title': 'Addition',
          'items': [
            {
              'number': 5,
              'type': 'open',
              'question': 'Add /s/ to the beginning of lip.',
              'expected': 'slip',
              'id': 'PA_11-13_S01_Q5',
            },
            {
              'number': 6,
              'type': 'open',
              'question': 'Add /t/ to the beginning of rip.',
              'expected': 'trip',
              'id': 'PA_11-13_S01_Q6',
            },
          ],
        },
        {
          'title': 'Syllable Awareness',
          'items': [
            {
              'number': 7,
              'type': 'open',
              'question': 'How many syllables are in computer?',
              'expected': '3',
              'id': 'PA_11-13_S01_Q7',
            },
            {
              'number': 8,
              'type': 'open',
              'question': 'How many syllables are in elephant?',
              'expected': '3',
              'id': 'PA_11-13_S01_Q8',
            },
          ],
        },
        {
          'title': 'Advanced Blending',
          'items': [
            {
              'number': 9,
              'type': 'open',
              'question': '/c/ + /o/ + /m/ + /p/ + /l/ + /e/ + /t/',
              'expected': 'complete',
              'id': 'PA_11-13_S01_Q9',
            },
          ],
        },
      ],
    },
    'ran': {
      'id': 'RAN_11-13_S01_MIXED_5x5_V2',
      'script':
          'Look at the items and name them from left to right as quickly and accurately as you can.',
      'go_script': 'Ready? Go.',
      'rows': [
        [
          {
            'label': 'B',
          },
          {
            'label': 'cat',
            'symbol': '🐱',
          },
          {
            'label': '4',
          },
          {
            'label': 'sun',
            'symbol': '☀️',
          },
          {
            'label': 'apple',
            'symbol': '🍎',
          },
        ],
        [
          {
            'label': 'cat',
            'symbol': '🐱',
          },
          {
            'label': 'B',
          },
          {
            'label': 'apple',
            'symbol': '🍎',
          },
          {
            'label': '4',
          },
          {
            'label': 'sun',
            'symbol': '☀️',
          },
        ],
        [
          {
            'label': '4',
          },
          {
            'label': 'sun',
            'symbol': '☀️',
          },
          {
            'label': 'B',
          },
          {
            'label': 'apple',
            'symbol': '🍎',
          },
          {
            'label': 'cat',
            'symbol': '🐱',
          },
        ],
        [
          {
            'label': 'apple',
            'symbol': '🍎',
          },
          {
            'label': '4',
          },
          {
            'label': 'sun',
            'symbol': '☀️',
          },
          {
            'label': 'cat',
            'symbol': '🐱',
          },
          {
            'label': 'B',
          },
        ],
        [
          {
            'label': 'sun',
            'symbol': '☀️',
          },
          {
            'label': 'apple',
            'symbol': '🍎',
          },
          {
            'label': 'cat',
            'symbol': '🐱',
          },
          {
            'label': 'B',
          },
          {
            'label': '4',
          },
        ],
      ],
    },
    'memory': {
      'condition': 'FORWARD',
      'script':
          'I will say some numbers. Say them back to me in the same order.',
      'levels': [
        {
          'label': '3 digits',
          'trials': [
            [7, 2, 9],
            [4, 8, 3],
          ],
        },
        {
          'label': '4 digits',
          'trials': [
            [6, 1, 9, 4],
            [3, 7, 2, 8],
          ],
        },
        {
          'label': '5 digits',
          'trials': [
            [8, 4, 1, 6, 3],
            [2, 9, 5, 7, 4],
          ],
        },
        {
          'label': '6 digits',
          'trials': [
            [7, 3, 9, 1, 5, 2],
            [4, 8, 2, 6, 9, 3],
          ],
        },
      ],
    },
  },
  '14-15': {
    'age_group': '14-15',
    'session': 'S01',
    'handwriting': {
      'intro_script':
          'You will now complete some writing tasks. Please work as you normally do.',
      'copy': {
        'id': 'HW_14-15_S01_COPY',
        'script':
            'Please copy the text exactly as it is written. Take the time you need and use your usual handwriting.',
        'text':
            'People increasingly depend on digital technology for communication, education, and access to information. However, the ability to organize ideas and communicate clearly through writing remains an important academic and practical skill.',
      },
      'dictation': {
        'id': 'HW_14-15_S01_DICT',
        'script': 'A sentence will be read aloud to you. Please listen carefully and write it down.',
        'note': 'The sentence may be repeated as many times as needed.',
        'text':
            'Effective communication requires people to organize their thoughts clearly and express them accurately.',
      },
    },
    'reading': {
      'id': 'R_14-15_S01',
      'script': 'Please read this passage aloud. Try to read it naturally.',
      'title': 'Technology',
      'passage':
          'Technology has changed the way students learn. Online resources provide quick access to information, but students must learn to identify reliable sources. Using technology effectively requires both curiosity and the ability to manage distractions.',
    },
    'phonological': {
      'sections': [
        {
          'title': 'Complex Phoneme Deletion',
          'items': [
            {
              'number': 1,
              'type': 'open',
              'question': 'street without /s/',
              'expected': 'treat',
              'id': 'PA_14-15_S01_Q1',
            },
            {
              'number': 2,
              'type': 'open',
              'question': 'spring without /s/',
              'expected': 'pring',
              'note': 'Verbatim protocol response',
              'id': 'PA_14-15_S01_Q2',
            },
          ],
        },
        {
          'title': 'Substitution',
          'items': [
            {
              'number': 3,
              'type': 'open',
              'question': 'Change /p/ in pride to /b/.',
              'expected': 'bride',
              'id': 'PA_14-15_S01_Q3',
            },
            {
              'number': 4,
              'type': 'open',
              'question': 'Change /k/ in clash to /f/.',
              'expected': 'flash',
              'id': 'PA_14-15_S01_Q4',
            },
          ],
        },
        {
          'title': 'Addition',
          'items': [
            {
              'number': 5,
              'type': 'open',
              'question': 'Add /s/ to beginning of park.',
              'expected': 'spark',
              'id': 'PA_14-15_S01_Q5',
            },
            {
              'number': 6,
              'type': 'open',
              'question': 'Add /t/ to beginning of rip.',
              'expected': 'trip',
              'id': 'PA_14-15_S01_Q6',
            },
          ],
        },
        {
          'title': 'Segmentation',
          'items': [
            {
              'number': 7,
              'type': 'open',
              'question': 'Break: strength',
              'expected': '/s/ /t/ /r/ /e/ /ŋ/ /θ/',
              'id': 'PA_14-15_S01_Q7',
            },
          ],
        },
        {
          'title': 'Complex Blending',
          'items': [
            {
              'number': 8,
              'type': 'open',
              'question': '/k/ /ə/ /n/ /s/ /t/ /r/ /ʌ/ /k/ /t/',
              'expected': 'construct',
              'id': 'PA_14-15_S01_Q8',
            },
          ],
        },
        {
          'title': 'Manipulation',
          'items': [
            {
              'number': 9,
              'type': 'open',
              'question': 'Replace first sound of glow with /f/.',
              'expected': 'flow',
              'id': 'PA_14-15_S01_Q9',
            },
            {
              'number': 10,
              'type': 'open',
              'question': 'Remove first sound from bright.',
              'expected': 'right',
              'id': 'PA_14-15_S01_Q10',
            },
          ],
        },
      ],
    },
    'ran': {
      'id': 'RAN_14-15_S01_MIXED_5x5_V2',
      'script':
          'Look at the items and name them from left to right as quickly and accurately as you can.',
      'go_script': 'Ready? Go.',
      'rows': [
        [
          {
            'label': 'Red',
            'symbol': '🔴',
          },
          {
            'label': 'A',
          },
          {
            'label': 'Blue',
            'symbol': '🔵',
          },
          {
            'label': '7',
          },
          {
            'label': '2',
          },
        ],
        [
          {
            'label': 'A',
          },
          {
            'label': '2',
          },
          {
            'label': 'Red',
            'symbol': '🔴',
          },
          {
            'label': 'Blue',
            'symbol': '🔵',
          },
          {
            'label': '7',
          },
        ],
        [
          {
            'label': 'Blue',
            'symbol': '🔵',
          },
          {
            'label': 'Red',
            'symbol': '🔴',
          },
          {
            'label': '7',
          },
          {
            'label': '2',
          },
          {
            'label': 'A',
          },
        ],
        [
          {
            'label': '2',
          },
          {
            'label': '7',
          },
          {
            'label': 'A',
          },
          {
            'label': 'Red',
            'symbol': '🔴',
          },
          {
            'label': 'Blue',
            'symbol': '🔵',
          },
        ],
        [
          {
            'label': '7',
          },
          {
            'label': 'Blue',
            'symbol': '🔵',
          },
          {
            'label': '2',
          },
          {
            'label': 'A',
          },
          {
            'label': 'Red',
            'symbol': '🔴',
          },
        ],
      ],
    },
    'memory': {
      'condition': 'FORWARD',
      'script':
          'I will say some numbers. Say them back to me in the same order.',
      'levels': [
        {
          'label': '3 digits',
          'trials': [
            [7, 2, 9],
            [4, 8, 3],
          ],
        },
        {
          'label': '4 digits',
          'trials': [
            [6, 1, 9, 4],
            [3, 7, 2, 8],
          ],
        },
        {
          'label': '5 digits',
          'trials': [
            [8, 4, 1, 6, 3],
            [2, 9, 5, 7, 4],
          ],
        },
        {
          'label': '6 digits',
          'trials': [
            [7, 3, 9, 1, 5, 2],
            [4, 8, 2, 6, 9, 3],
          ],
        },
      ],
    },
  },
};
