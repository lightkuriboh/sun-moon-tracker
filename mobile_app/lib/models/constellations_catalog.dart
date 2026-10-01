import 'ephemeris_models.dart';

/// Predefined catalog of famous, photographic, and navigational constellations.
class ConstellationCatalog {
  static const List<ConstellationDef> all = [
    // 1. Orion
    ConstellationDef(
      id: 'orion',
      name: 'Orion',
      englishName: 'The Hunter',
      category: 'Equatorial / Iconic',
      description: 'Iconic winter constellation featuring Betelgeuse, Rigel, the Orion Belt, and Great Nebula M42.',
      stars: [
        ConstellationStarDef(name: 'Betelgeuse', raHours: 5.919, decDeg: 7.407, magnitude: 0.50), // 0
        ConstellationStarDef(name: 'Rigel', raHours: 5.242, decDeg: -8.201, magnitude: 0.13),      // 1
        ConstellationStarDef(name: 'Bellatrix', raHours: 5.419, decDeg: 6.349, magnitude: 1.64),  // 2
        ConstellationStarDef(name: 'Saiph', raHours: 5.796, decDeg: -9.669, magnitude: 2.07),      // 3
        ConstellationStarDef(name: 'Alnitak', raHours: 5.679, decDeg: -1.942, magnitude: 1.77),    // 4
        ConstellationStarDef(name: 'Alnilam', raHours: 5.603, decDeg: -1.201, magnitude: 1.69),    // 5
        ConstellationStarDef(name: 'Mintaka', raHours: 5.533, decDeg: -0.299, magnitude: 2.23),    // 6
      ],
      lines: [
        [4, 5], [5, 6], // Belt
        [0, 2], [2, 6], [6, 1], [1, 3], [3, 4], [4, 0], // Body hourglass
      ],
    ),

    // 2. Ursa Major
    ConstellationDef(
      id: 'ursa_major',
      name: 'Ursa Major',
      englishName: 'Great Bear (Big Dipper)',
      category: 'Northern / Navigation',
      description: 'Famous asterism used for celestial navigation. Merak and Dubhe point directly to Polaris.',
      stars: [
        ConstellationStarDef(name: 'Dubhe', raHours: 11.062, decDeg: 61.750, magnitude: 1.79),  // 0
        ConstellationStarDef(name: 'Merak', raHours: 11.031, decDeg: 56.382, magnitude: 2.37),  // 1
        ConstellationStarDef(name: 'Phecda', raHours: 11.897, decDeg: 53.695, magnitude: 2.44), // 2
        ConstellationStarDef(name: 'Megrez', raHours: 12.257, decDeg: 57.032, magnitude: 3.31), // 3
        ConstellationStarDef(name: 'Alioth', raHours: 12.900, decDeg: 55.959, magnitude: 1.77), // 4
        ConstellationStarDef(name: 'Mizar', raHours: 13.398, decDeg: 54.925, magnitude: 2.23),  // 5
        ConstellationStarDef(name: 'Alkaid', raHours: 13.792, decDeg: 49.313, magnitude: 1.86), // 6
      ],
      lines: [
        [0, 1], [1, 2], [2, 3], [3, 0], // Bowl
        [3, 4], [4, 5], [5, 6],         // Handle
      ],
    ),

    // 3. Ursa Minor
    ConstellationDef(
      id: 'ursa_minor',
      name: 'Ursa Minor',
      englishName: 'Little Dipper',
      category: 'Northern / Navigation',
      description: 'Contains Polaris, the North Star, aligning almost directly with Earth’s celestial north pole.',
      stars: [
        ConstellationStarDef(name: 'Polaris', raHours: 2.530, decDeg: 89.264, magnitude: 1.98), // 0
        ConstellationStarDef(name: 'Yildun', raHours: 17.537, decDeg: 86.586, magnitude: 4.36),  // 1
        ConstellationStarDef(name: 'Anwar', raHours: 16.766, decDeg: 82.037, magnitude: 4.21),   // 2
        ConstellationStarDef(name: 'Akhfa', raHours: 15.734, decDeg: 77.794, magnitude: 4.25),   // 3
        ConstellationStarDef(name: 'Kochab', raHours: 14.845, decDeg: 74.155, magnitude: 2.08),  // 4
        ConstellationStarDef(name: 'Pherkad', raHours: 15.346, decDeg: 71.834, magnitude: 3.05), // 5
        ConstellationStarDef(name: 'Urodelus', raHours: 16.291, decDeg: 75.755, magnitude: 4.95),// 6
      ],
      lines: [
        [0, 1], [1, 2], [2, 3],         // Tail / Handle
        [3, 4], [4, 5], [5, 6], [6, 3], // Little Bowl
      ],
    ),

    // 4. Cassiopeia
    ConstellationDef(
      id: 'cassiopeia',
      name: 'Cassiopeia',
      englishName: 'The Queen',
      category: 'Northern Sky',
      description: 'Distinctive W-shaped circumpolar asterism opposite the Big Dipper in northern skies.',
      stars: [
        ConstellationStarDef(name: 'Caph', raHours: 0.153, decDeg: 59.150, magnitude: 2.28),    // 0
        ConstellationStarDef(name: 'Schedar', raHours: 0.675, decDeg: 56.537, magnitude: 2.24), // 1
        ConstellationStarDef(name: 'Navi', raHours: 0.945, decDeg: 60.717, magnitude: 2.15),    // 2
        ConstellationStarDef(name: 'Ruchbah', raHours: 1.427, decDeg: 60.235, magnitude: 2.68), // 3
        ConstellationStarDef(name: 'Segin', raHours: 1.905, decDeg: 63.670, magnitude: 3.37),   // 4
      ],
      lines: [
        [0, 1], [1, 2], [2, 3], [3, 4], // Iconic W shape
      ],
    ),

    // 5. Crux
    ConstellationDef(
      id: 'crux',
      name: 'Crux',
      englishName: 'Southern Cross',
      category: 'Southern / Navigation',
      description: 'The defining navigational landmark of the Southern Hemisphere, pointing towards the South Celestial Pole.',
      stars: [
        ConstellationStarDef(name: 'Acrux', raHours: 12.443, decDeg: -63.099, magnitude: 0.77),  // 0
        ConstellationStarDef(name: 'Mimosa', raHours: 12.795, decDeg: -59.689, magnitude: 1.25), // 1
        ConstellationStarDef(name: 'Gacrux', raHours: 12.519, decDeg: -57.113, magnitude: 1.64), // 2
        ConstellationStarDef(name: 'Imai', raHours: 12.252, decDeg: -58.749, magnitude: 2.79),   // 3
        ConstellationStarDef(name: 'Ginan', raHours: 12.355, decDeg: -60.401, magnitude: 3.59),  // 4
      ],
      lines: [
        [0, 2], // Vertical beam (Acrux - Gacrux)
        [1, 3], // Horizontal crossbar (Mimosa - Imai)
      ],
    ),

    // 6. Scorpius
    ConstellationDef(
      id: 'scorpius',
      name: 'Scorpius',
      englishName: 'The Scorpion',
      category: 'Zodiac / Milky Way',
      description: 'Bright red supergiant Antares is the heart of the scorpion, immersed inside the Milky Way galactic rift.',
      stars: [
        ConstellationStarDef(name: 'Antares', raHours: 16.490, decDeg: -26.432, magnitude: 1.06),  // 0
        ConstellationStarDef(name: 'Graffias', raHours: 16.090, decDeg: -19.805, magnitude: 2.62), // 1
        ConstellationStarDef(name: 'Dschubba', raHours: 16.006, decDeg: -22.622, magnitude: 2.29), // 2
        ConstellationStarDef(name: 'Pi Sco', raHours: 15.981, decDeg: -26.115, magnitude: 2.89),   // 3
        ConstellationStarDef(name: 'Sargas', raHours: 17.622, decDeg: -42.998, magnitude: 1.86),   // 4
        ConstellationStarDef(name: 'Shaula', raHours: 17.560, decDeg: -37.104, magnitude: 1.62),   // 5
        ConstellationStarDef(name: 'Lesath', raHours: 17.513, decDeg: -37.296, magnitude: 2.70),   // 6
      ],
      lines: [
        [1, 2], [2, 3], [2, 0], // Claws & head
        [0, 4], [4, 5], [5, 6], // Body curl to stinger
      ],
    ),

    // 7. Cygnus
    ConstellationDef(
      id: 'cygnus',
      name: 'Cygnus',
      englishName: 'Northern Cross (Swan)',
      category: 'Northern / Milky Way',
      description: 'Flying along the northern Milky Way, featuring bright star Deneb (part of Summer Triangle).',
      stars: [
        ConstellationStarDef(name: 'Deneb', raHours: 20.696, decDeg: 45.280, magnitude: 1.25),   // 0
        ConstellationStarDef(name: 'Albireo', raHours: 19.512, decDeg: 27.960, magnitude: 3.05), // 1
        ConstellationStarDef(name: 'Sadr', raHours: 20.373, decDeg: 40.257, magnitude: 2.23),    // 2
        ConstellationStarDef(name: 'Gienah', raHours: 20.770, decDeg: 33.970, magnitude: 2.48),  // 3
        ConstellationStarDef(name: 'Delta Cyg', raHours: 19.749, decDeg: 45.131, magnitude: 2.86), // 4
      ],
      lines: [
        [0, 2], [2, 1], // Long cross spine
        [4, 2], [2, 3], // Cross wings
      ],
    ),

    // 8. Canis Major
    ConstellationDef(
      id: 'canis_major',
      name: 'Canis Major',
      englishName: 'The Great Dog',
      category: 'Equatorial / Brightest',
      description: 'Hosts Sirius, the brightest star in Earth’s night sky (magnitude -1.46).',
      stars: [
        ConstellationStarDef(name: 'Sirius', raHours: 6.752, decDeg: -16.716, magnitude: -1.46), // 0
        ConstellationStarDef(name: 'Mirzam', raHours: 6.378, decDeg: -17.956, magnitude: 1.98),  // 1
        ConstellationStarDef(name: 'Wezen', raHours: 7.140, decDeg: -26.393, magnitude: 1.83),   // 2
        ConstellationStarDef(name: 'Adhara', raHours: 6.977, decDeg: -28.972, magnitude: 1.50),  // 3
        ConstellationStarDef(name: 'Aludra', raHours: 7.402, decDeg: -29.303, magnitude: 2.45),  // 4
      ],
      lines: [
        [1, 0], [0, 2], [2, 3], [2, 4],
      ],
    ),

    // 9. Taurus
    ConstellationDef(
      id: 'taurus',
      name: 'Taurus',
      englishName: 'The Bull',
      category: 'Zodiac',
      description: 'Features red giant Aldebaran, the Hyades star cluster, and the magnificent Pleiades (Seven Sisters).',
      stars: [
        ConstellationStarDef(name: 'Aldebaran', raHours: 4.599, decDeg: 16.509, magnitude: 0.85), // 0
        ConstellationStarDef(name: 'Elnath', raHours: 5.438, decDeg: 28.607, magnitude: 1.65),    // 1
        ConstellationStarDef(name: 'Tianguan', raHours: 5.627, decDeg: 21.143, magnitude: 2.97),  // 2
        ConstellationStarDef(name: 'Ain', raHours: 4.477, decDeg: 19.180, magnitude: 3.53),       // 3
        ConstellationStarDef(name: 'Alcyone (Pleiades)', raHours: 3.791, decDeg: 24.105, magnitude: 2.87), // 4
      ],
      lines: [
        [0, 3], [3, 1], [0, 2], [3, 4],
      ],
    ),

    // 10. Leo
    ConstellationDef(
      id: 'leo',
      name: 'Leo',
      englishName: 'The Lion',
      category: 'Zodiac / Spring',
      description: 'Shaped like a crouching lion, with bright star Regulus at the bottom of the distinctive Sickle.',
      stars: [
        ConstellationStarDef(name: 'Regulus', raHours: 10.139, decDeg: 11.967, magnitude: 1.36), // 0
        ConstellationStarDef(name: 'Algieba', raHours: 10.333, decDeg: 19.842, magnitude: 2.01), // 1
        ConstellationStarDef(name: 'Denebola', raHours: 11.818, decDeg: 14.572, magnitude: 2.14),// 2
        ConstellationStarDef(name: 'Zosma', raHours: 11.235, decDeg: 20.524, magnitude: 2.56),   // 3
        ConstellationStarDef(name: 'Chertan', raHours: 11.237, decDeg: 15.429, magnitude: 3.33), // 4
        ConstellationStarDef(name: 'Rasalas', raHours: 9.882, decDeg: 26.007, magnitude: 3.88),   // 5
      ],
      lines: [
        [0, 1], [1, 5],         // Sickle / Mane
        [1, 3], [3, 4], [4, 0], // Body
        [3, 2], [4, 2],         // Hindquarters & tail
      ],
    ),

    // 11. Pegasus
    ConstellationDef(
      id: 'pegasus',
      name: 'Pegasus',
      englishName: 'The Winged Horse',
      category: 'Northern / Autumn',
      description: 'Known for the Great Square of Pegasus, a vast quadrilateral dominating autumn evening skies.',
      stars: [
        ConstellationStarDef(name: 'Markab', raHours: 23.079, decDeg: 15.205, magnitude: 2.49),    // 0
        ConstellationStarDef(name: 'Scheat', raHours: 23.063, decDeg: 28.083, magnitude: 2.44),    // 1
        ConstellationStarDef(name: 'Algenib', raHours: 0.221, decDeg: 15.183, magnitude: 2.84),    // 2
        ConstellationStarDef(name: 'Alpheratz', raHours: 0.139, decDeg: 29.090, magnitude: 2.07),  // 3
      ],
      lines: [
        [0, 1], [1, 3], [3, 2], [2, 0], // Great Square
      ],
    ),

    // 12. Gemini
    ConstellationDef(
      id: 'gemini',
      name: 'Gemini',
      englishName: 'The Twins',
      category: 'Zodiac / Winter',
      description: 'Twin stars Castor and Pollux anchor this prominent zodiac constellation near the Milky Way.',
      stars: [
        ConstellationStarDef(name: 'Castor', raHours: 7.577, decDeg: 31.888, magnitude: 1.58),  // 0
        ConstellationStarDef(name: 'Pollux', raHours: 7.755, decDeg: 28.026, magnitude: 1.16),  // 1
        ConstellationStarDef(name: 'Alhena', raHours: 6.629, decDeg: 16.399, magnitude: 1.93),  // 2
        ConstellationStarDef(name: 'Wasat', raHours: 7.335, decDeg: 21.982, magnitude: 3.52),   // 3
        ConstellationStarDef(name: 'Mebsuta', raHours: 6.733, decDeg: 25.131, magnitude: 3.06), // 4
        ConstellationStarDef(name: 'Tejat', raHours: 6.383, decDeg: 22.514, magnitude: 2.87),   // 5
      ],
      lines: [
        [0, 1], [0, 4], [4, 5], [1, 3], [3, 2],
      ],
    ),
  ];

  static ConstellationDef? getById(String id) {
    for (final c in all) {
      if (c.id == id) return c;
    }
    return null;
  }
}
