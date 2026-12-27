// SPDX-License-Identifier: GPL-3.0-or-later
import 'internet_messung.dart';

/// Im Browser gibt es keine Sockets: dort misst der Server.
InternetMesser geraeteMesser() => throw UnsupportedError('Im Browser misst der Server');
