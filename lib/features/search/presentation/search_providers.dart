import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../data/search_api.dart';

final searchApiProvider = Provider<SearchApi>((ref) => SearchApi());
