import 'content.dart';

/// Session 2, transcribed from ASSESSOR_QUESTION_GUIDE.md (Protocol v2.1).
/// test/session2_content_test.dart compares it with the guide.
///
/// The number sequences are those of Session 1, to be repeated backwards.
final Map<String, Map<String, Object?>> session2 = {
  '5-7': _session(
    '5-7',
    copy: 'The sun is bright today.',
    dictation: 'The boy found a small red ball.',
    title: 'At the Park',
    passage:
        'Ravi went to the park with his mother. He played on the swing and ran '
        'on the grass.',
    sections: [
      _letterSounds({
        'M': '/m/',
        'S': '/s/',
        'T': '/t/',
        'P': '/p/',
        'B': '/b/',
      }),
      _rhymes('Rhyming', [
        ('cat', 'hat', true),
        ('sun', 'run', true),
        ('cake', 'make', true),
        ('dog', 'fish', false),
        ('ball', 'tree', false),
      ]),
      _sounds('Initial Sound', 'first', {
        'sun': '/s/',
        'ball': '/b/',
        'fish': '/f/',
        'moon': '/m/',
        'dog': '/d/',
      }),
      _sounds('Final Sound', 'last', {
        'cat': '/t/',
        'sun': '/n/',
        'dog': '/g/',
        'map': '/p/',
        'fish': '/ʃ/',
      }),
    ],
    ranKind: 'OBJECTS',
    ran: [
      'ball apple sun dog cat',
      'sun cat ball apple dog',
      'cat sun dog ball apple',
      'dog ball apple cat sun',
      'apple dog cat sun ball',
    ],
  ),
  '8-10': _session(
    '8-10',
    copy: 'After school, Arjun went to the playground with his friends. They '
        'played football for a while and then sat under a shady tree to drink '
        'some water.',
    dictation:
        'The students carefully organized their books before the class began.',
    title: 'A Rainy Morning',
    passage:
        'It started raining while Sara was getting ready for school. She packed '
        'her books in her bag. The roads were wet, but she reached school '
        'safely with her brother.',
    sections: [
      _rhymes('Rhyming', [
        ('light', 'night', true),
        ('tree', 'free', true),
        ('chair', 'bear', true),
        ('house', 'mouse', true),
        ('book', 'sun', false),
      ]),
      _sounds('Initial Phoneme', 'first', {
        'plant': '/p/',
        'school': '/s/',
        'green': '/g/',
        'train': '/t/',
        'clock': '/k/',
      }),
      _sounds('Final Phoneme', 'last', {
        'milk': '/k/',
        'hand': '/d/',
        'fish': '/ʃ/',
        'lamp': '/p/',
        'boat': '/t/',
      }),
      _open('Blending', {
        'Say the word: /s/ + /t/ + /o/ + /p/': 'stop',
        'Say the word: /f/ + /l/ + /a/ + /g/': 'flag',
        'Say the word: /c/ + /r/ + /a/ + /b/': 'crab',
        'Say the word: /s/ + /p/ + /i/ + /n/': 'spin',
        'Say the word: /b/ + /r/ + /i/ + /ck/': 'brick',
      }),
      _open('Deletion', {
        'Say cat without /k/.': 'at',
        'Say plane without /p/.': 'lane',
        'Say stop without /s/.': 'top',
        'Say smile without /s/.': 'mile',
        'Say train without /t/.': 'rain',
      }),
      _open('Substitution', {
        'Change /m/ in map to /t/.': 'tap',
        'Change /c/ in cat to /h/.': 'hat',
        'Change /p/ in pan to /m/.': 'man',
        'Change /b/ in bat to /h/.': 'hat',
        'Change /s/ in sun to /r/.': 'run',
      }),
    ],
    ranKind: 'LETTERS',
    ran: ['E C D B A', 'B A C D E', 'C D E A B', 'D B A E C', 'A E B C D'],
  ),
  '11-13': _session(
    '11-13',
    copy: 'Many students use computers and mobile devices for learning. While '
        'technology makes information easier to access, students should also '
        'develop good study habits and learn how to use digital resources '
        'responsibly.',
    dictation:
        'The students carefully completed their science project before the '
        'school exhibition.',
    title: 'Exercise',
    passage:
        'Regular exercise keeps our body healthy and gives us more energy. '
        'Activities such as walking, cycling, and playing sports can improve '
        'fitness. Exercise can also help students feel relaxed and concentrate '
        'better while studying.',
    sections: [
      _open('Complex Segmentation', {
        for (final word in ['plant', 'bright', 'school', 'spring', 'street'])
          'Identify the individual sounds in $word.': null,
      }),
      _open('Deletion', {
        'Say street without /s/.': null,
        'Say splash without /s/.': null,
        'Say plane without /p/.': null,
        'Say bright without /b/.': null,
        'Say train without /t/.': null,
      }),
      _open('Substitution', {
        'Change the first sound of bright to /f/.': null,
        'Change the first sound of clap to /s/.': null,
        'Change the first sound of train to /b/.': null,
        'Change the first sound of light to /m/.': null,
        'Change the final sound of cat to /p/.': null,
      }),
    ],
    ranKind: 'MIXED',
    ran: [
      'car 5 M fish tree',
      'M tree fish 5 car',
      '5 fish car tree M',
      'fish M tree car 5',
      'tree car 5 M fish',
    ],
  ),
  '14-15': _session(
    '14-15',
    copy: 'The rapid development of technology has transformed many aspects of '
        'everyday life. While digital tools provide convenient ways to learn '
        'and communicate, students must also develop responsible habits when '
        'using technology and accessing information online.',
    dictation:
        'Clear writing allows people to express their ideas and explain their '
        'thoughts accurately.',
    title: 'Learning From Mistakes',
    passage:
        'Mistakes are a natural part of learning. When students understand why '
        'an answer is wrong, they can change their approach and try again. '
        'Careful practice and useful feedback can gradually improve their '
        'skills and confidence.',
    sections: [
      _open('Complex Manipulation', {
        'Remove first sound from spring.': null,
        'Remove first sound from street.': null,
        'Change first sound of glowing to /k/.': null,
        'Change first sound of bright to /f/.': null,
        'Change final sound of plant to /k/.': null,
      }),
      _open('Advanced Segmentation', {
        for (final word in [
          'strength',
          'spring',
          'splash',
          'bright',
          'transport',
        ])
          'Identify the individual sounds in $word.': null,
      }),
    ],
    ranKind: 'MIXED',
    ran: [
      '9 5 M cup hat',
      '5 9 cup hat M',
      'hat M 9 5 cup',
      'M cup hat 9 5',
      'cup hat 5 M 9',
    ],
  ),
};

const _symbols = {
  'ball': '⚽',
  'apple': '🍎',
  'dog': '🐶',
  'cat': '🐱',
  'sun': '☀️',
  'fish': '🐟',
  'car': '🚗',
  'tree': '🌳',
};

typedef _Section = ({
  String title,
  String idPrefix,
  List<Map<String, Object?>> items,
});

/// The child says the sound of a letter that is shown.
_Section _letterSounds(Map<String, String> letters) => (
      title: 'Grapheme–Phoneme Knowledge',
      idPrefix: 'GP',
      items: [
        for (final MapEntry(key: letter, value: sound) in letters.entries)
          {
            'type': openItem,
            'question':
                'Show the letter to the child. What sound does it make?',
            'stimulus': letter,
            'expected': sound,
          },
      ],
    );

/// Yes/no questions, marked automatically like other multiple choice.
_Section _rhymes(String title, List<(String, String, bool)> pairs) => (
      title: title,
      idPrefix: 'PA',
      items: [
        for (final (a, b, rhymes) in pairs)
          {
            'type': multipleChoice,
            'question': 'Does $a rhyme with $b?',
            'options': [
              {'key': 'A', 'text': 'Yes'},
              {'key': 'B', 'text': 'No'},
            ],
            'expected': rhymes ? 'Yes' : 'No',
          },
      ],
    );

_Section _sounds(String title, String which, Map<String, String> words) =>
    _open(title, {
      for (final MapEntry(key: word, value: sound) in words.entries)
        'What is the $which sound in $word?': sound,
    });

/// Spoken answers, marked by the assessor. A null answer means the protocol
/// gives none and the assessor judges the response.
_Section _open(String title, Map<String, String?> questions) => (
      title: title,
      idPrefix: 'PA',
      items: [
        for (final MapEntry(key: question, value: expected)
            in questions.entries)
          {
            'type': openItem,
            'question': question,
            if (expected != null) 'expected': expected,
          },
      ],
    );

Map<String, Object?> _session(
  String ageGroup, {
  required String copy,
  required String dictation,
  required String title,
  required String passage,
  required List<_Section> sections,
  required String ranKind,
  required List<String> ran,
}) {
  final first = session1Content(ageGroup);
  final writing = first['handwriting'] as Map;
  final id = '${ageGroup}_$session2Id';
  var number = 0;
  final perPrefix = <String, int>{};
  return {
    'age_group': ageGroup,
    'session': session2Id,
    'handwriting': {
      'intro_script': writing['intro_script'],
      'copy': {
        ...(writing['copy'] as Map).cast<String, Object?>(),
        'id': 'HW_${id}_COPY',
        'text': copy,
      },
      'dictation': {
        ...(writing['dictation'] as Map).cast<String, Object?>(),
        'id': 'HW_${id}_DICT',
        'text': dictation,
      },
    },
    'reading': {
      ...(first['reading'] as Map).cast<String, Object?>(),
      'id': 'R_$id',
      'title': title,
      'passage': passage,
    },
    'phonological': {
      'sections': [
        for (final section in sections)
          {
            'title': section.title,
            'items': [
              for (final item in section.items)
                {
                  'number': ++number,
                  ...item,
                  'id': '${section.idPrefix}_${id}_Q'
                      '${perPrefix.update(section.idPrefix, (n) => n + 1, ifAbsent: () => 1)}',
                },
            ],
          },
      ],
    },
    'ran': {
      ...(first['ran'] as Map).cast<String, Object?>(),
      'id': 'RAN_${id}_${ranKind}_5x5_V2',
      'rows': [
        for (final row in ran)
          [
            for (final label in row.split(' '))
              {
                'label': label,
                if (_symbols[label] case final symbol?) 'symbol': symbol,
              },
          ],
      ],
    },
    'memory': {
      'condition': backward,
      'script':
          'I will say some numbers. Say them back to me in reverse order.',
      'levels': (first['memory'] as Map)['levels'],
    },
  };
}
