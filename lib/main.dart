import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:intl/intl.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'dart:io';
import 'package:path_provider/path_provider.dart'; 
import 'package:share_plus/share_plus.dart';
import 'package:file_picker/file_picker.dart';

void main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await initializeDateFormatting('it_IT', null);
  runApp(const WorkTrackerApp());
}

class WorkTrackerApp extends StatelessWidget {
  const WorkTrackerApp({Key? key}) : super(key: key);

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'Ore Lavoro',
      theme: ThemeData(primarySwatch: Colors.blue, useMaterial3: true),
      home: const MainScreen(),
    );
  }
}

// --- MODELLO DATI ---
class WorkDay {
  final DateTime date;
  final bool isFullDay;
  final double partialHours;
  final double overtimeHours;

  WorkDay({
    required this.date,
    required this.isFullDay,
    required this.partialHours,
    required this.overtimeHours,
  });

  Map<String, dynamic> toJson() => {
        'date': date.toIso8601String(),
        'isFullDay': isFullDay,
        'partialHours': partialHours,
        'overtimeHours': overtimeHours,
      };

  factory WorkDay.fromJson(Map<String, dynamic> json) => WorkDay(
        date: DateTime.parse(json['date']),
        isFullDay: json['isFullDay'],
        partialHours: json['partialHours'],
        overtimeHours: json['overtimeHours'],
      );
}

// --- SCHERMATA PRINCIPALE ---
class MainScreen extends StatefulWidget {
  const MainScreen({Key? key}) : super(key: key);

  @override
  _MainScreenState createState() => _MainScreenState();
}

class _MainScreenState extends State<MainScreen> {
  int _currentIndex = 0;
  
  double dailyPay = 0.0;
  double overtimePercentage = 0.0;
  List<WorkDay> workDays = [];

  @override
  void initState() {
    super.initState();
    _loadData();
  }

  // Caricamento dati da Shared Preferences
  Future<void> _loadData() async {
    final prefs = await SharedPreferences.getInstance();
    setState(() {
      dailyPay = prefs.getDouble('dailyPay') ?? 0.0;
      overtimePercentage = prefs.getDouble('overtimePercentage') ?? 0.0;
      
      final String? daysJson = prefs.getString('workDays');
      if (daysJson != null) {
        final List<dynamic> decoded = jsonDecode(daysJson);
        workDays = decoded.map((e) => WorkDay.fromJson(e)).toList();
      }
    });
  }

  // Salvataggio dati su Shared Preferences
  Future<void> _saveData() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setDouble('dailyPay', dailyPay);
    await prefs.setDouble('overtimePercentage', overtimePercentage);
    
    final String daysJson = jsonEncode(workDays.map((e) => e.toJson()).toList());
    await prefs.setString('workDays', daysJson);
  }

  // 1. ESPORTA IL BACKUP
Future<void> _exportBackup() async {
  try {
    final prefs = await SharedPreferences.getInstance();
    
    // Creiamo una mappa contenente TUTTI i dati dell'app
    final Map<String, dynamic> backupData = {
      'dailyPay': prefs.getDouble('dailyPay') ?? 0.0,
      'overtimePercentage': prefs.getDouble('overtimePercentage') ?? 0.0,
      'workDays': prefs.getString('workDays') ?? '[]',
    };

    // Convertiamo l'intera mappa in una stringa di testo JSON
    final String jsonBackup = jsonEncode(backupData);

    // Creiamo un file temporaneo nello smartphone per poterlo condividere
    final directory = await getTemporaryDirectory();
    final String dateString = DateFormat('yyyyMMdd_HHmmss').format(DateTime.now());
    final File backupFile = File('${directory.path}/backup_ore_lavoro_$dateString.json');
    
    // Scriviamo il testo nel file
    await backupFile.writeAsString(jsonBackup);

    // Apriamo il menu di condivisione dello smartphone
    final XFile xFile = XFile(backupFile.path);
    await Share.shareXFiles([xFile], text: 'Backup Ore Lavoro');
  } catch (e) {
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text('Errore durante l\'esportazione: $e')),
    );
  }
}

// 2. IMPORTA IL BACKUP
Future<void> _importBackup() async {
  try {
    // Apre il selettore di file dello smartphone filtrando solo i file .json
    FilePickerResult? result = await FilePicker.platform.pickFiles(
      type: FileType.custom,
      allowedExtensions: ['json'],
    );

    if (result != null && result.files.single.path != null) {
      final File file = File(result.files.single.path!);
      final String content = await file.readAsString();

      // Decodifichiamo il JSON ricevuto
      final Map<String, dynamic> decodedData = jsonDecode(content);

      // Validazione minima per essere sicuri che sia il file corretto della nostra app
      if (!decodedData.containsKey('dailyPay') || !decodedData.containsKey('workDays')) {
        throw const FormatException('File di backup non valido o corrotto.');
      }

      // Salviamo i dati letti nelle SharedPreferences
      final prefs = await SharedPreferences.getInstance();
      await prefs.setDouble('dailyPay', decodedData['dailyPay']);
      await prefs.setDouble('overtimePercentage', decodedData['overtimePercentage']);
      await prefs.setString('workDays', decodedData['workDays']);

      // Ricarichiamo l'interfaccia grafica dell'app con i nuovi dati
      await _loadData();

      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Backup ripristinato con successo! Data aggiornati.')),
      );
    }
  } catch (e) {
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text('Errore durante l\'importazione: $e')),
    );
  }
}

  void _addWorkDay(WorkDay day) {
    setState(() {
      // Rimuove un eventuale inserimento precedente per lo stesso giorno
      workDays.removeWhere((d) => 
        d.date.year == day.date.year && 
        d.date.month == day.date.month && 
        d.date.day == day.date.day
      );
      workDays.add(day);
    });
    _saveData();
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(content: Text('Giornata salvata con successo!')),
    );
  }

  void _deleteWorkDay(WorkDay day) {
  setState(() {
    // Cerca e rimuove la giornata che ha la stessa identica data
    workDays.removeWhere((d) => 
      d.date.year == day.date.year && 
      d.date.month == day.date.month && 
      d.date.day == day.date.day
    );
  });
  _saveData(); // Sovrascrive il file in locale con la lista aggiornata
  ScaffoldMessenger.of(context).showSnackBar(
    const SnackBar(content: Text('Giornata eliminata con successo.')),
  );
}

  void _updateSettings(double newPay, double newOvertime) {
    setState(() {
      dailyPay = newPay;
      overtimePercentage = newOvertime;
    });
    _saveData();
  }

  @override
  Widget build(BuildContext context) {
    final List<Widget> tabs = [
      InsertTab(onSave: _addWorkDay),
      SummaryTab(
        workDays: workDays, 
        dailyPay: dailyPay, 
        overtimePercentage: overtimePercentage,
        onDelete: _deleteWorkDay,
      ),
      SettingsTab(
        dailyPay: dailyPay, 
        overtimePercentage: overtimePercentage, 
        onSave: _updateSettings,
        onExportBackup: _exportBackup,
        onImportBackup: _importBackup,
      ),
    ];

    return Scaffold(
      appBar: AppBar(title: const Text('Gestione Ore Lavoro')),
      body: dailyPay == 0.0 && _currentIndex != 2 
          ? const Center(child: Text('Imposta prima la paga base nelle Impostazioni.'))
          : tabs[_currentIndex],
      bottomNavigationBar: BottomNavigationBar(
        currentIndex: _currentIndex,
        onTap: (index) => setState(() => _currentIndex = index),
        items: const [
          BottomNavigationBarItem(icon: Icon(Icons.edit_calendar), label: 'Inserisci'),
          BottomNavigationBarItem(icon: Icon(Icons.account_balance_wallet), label: 'Riepilogo'),
          BottomNavigationBarItem(icon: Icon(Icons.settings), label: 'Impostazioni'),
        ],
      ),
    );
  }
}

// --- TAB 1: INSERIMENTO ---
class InsertTab extends StatefulWidget {
  final Function(WorkDay) onSave;
  const InsertTab({Key? key, required this.onSave}) : super(key: key);

  @override
  _InsertTabState createState() => _InsertTabState();
}

class _InsertTabState extends State<InsertTab> {
  // Chiave globale per gestire la validazione del form
  final _formKey = GlobalKey<FormState>();

  DateTime selectedDate = DateTime.now();
  bool isFullDay = true;
  final TextEditingController partialHoursCtrl = TextEditingController();
  final TextEditingController overtimeCtrl = TextEditingController();

  // Funzione helper per verificare se un numero ha uno stacco di massimo 0.5
  // Esempio: 1.5 % 0.5 = 0 (Valido) | 1.4 % 0.5 = 0.4 (Non valido)
  String? _validateHours(String? value) {
    if (value == null || value.trim().isEmpty) {
      return null; // Il campo può essere vuoto (es. 0 ore)
    }
    
    // Sostituisce l'eventuale virgola con il punto per i decimali
    final sanitizedValue = value.replaceAll(',', '.');
    final double? hours = double.tryParse(sanitizedValue);
    
    if (hours == null) {
      return 'Inserisci un numero valido';
    }
    
    if (hours < 0) {
      return 'Il valore non può essere negativo';
    }

    // Controlla se il resto della divisione per 0.5 è zero (o molto vicino, per evitare bug dei decimali nei computer)
    final remainder = hours % 0.5;
    if (remainder > 0.0001 && remainder < 0.4999) {
      return 'Usa scatti di 0.5 ore (es. 1.5, 2.0)';
    }
    
    return null; // Validazione superata
  }

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.all(16.0),
      child: Form(
        key: _formKey, // Avvolgiamo tutto nel Form
        child: ListView(
          children: [
            // Selezione Data
            ListTile(
              title: Text('Data: ${DateFormat('dd/MM/yyyy', 'it_IT').format(selectedDate)}'),
              trailing: const Icon(Icons.calendar_today),
              onTap: () async {
                DateTime? picked = await showDatePicker(
                  context: context,
                  initialDate: selectedDate,
                  firstDate: DateTime(2000),
                  lastDate: DateTime(2101),
                );
                if (picked != null) setState(() => selectedDate = picked);
              },
            ),
            const Divider(),
            
            // Toggle Giornata Intera
            SwitchListTile(
              title: const Text('Giornata Intera'),
              value: isFullDay,
              onChanged: (val) {
                setState(() {
                  isFullDay = val;
                  if (isFullDay) partialHoursCtrl.clear();
                });
              },
            ),
            
            // Ore Parziali (Usiamo TextFormField al posto di TextField per attivare il validatore)
            if (!isFullDay) ...[
              TextFormField(
                controller: partialHoursCtrl,
                decoration: const InputDecoration(
                  labelText: 'Ore lavorate',
                  helperText: 'Accetta scatti di mezz\'ora (es. 4.0, 4.5, 5.0)',
                  border: OutlineInputBorder(),
                ),
                keyboardType: const TextInputType.numberWithOptions(decimal: true),
                validator: _validateHours, // Assegniamo la funzione di controllo
              ),
              const SizedBox(height: 16),
            ],
            
            // Straordinari
            TextFormField(
              controller: overtimeCtrl,
              decoration: const InputDecoration(
                labelText: 'Ore di straordinario',
                helperText: 'Accetta scatti di mezz\'ora (es. 0.5, 1.0, 1.5)',
                border: OutlineInputBorder(),
              ),
              keyboardType: const TextInputType.numberWithOptions(decimal: true),
              validator: _validateHours, // Assegniamo la stessa funzione di controllo
            ),
            const SizedBox(height: 32),
            
            ElevatedButton(
              onPressed: () {
                // Prima di salvare, controlla se tutti i validatori restituiscono "null" (nessun errore)
                if (_formKey.currentState!.validate()) {
                  // Se il form è valido, estraiamo i dati sostituendo le virgole con i punti
                  double partial = double.tryParse(partialHoursCtrl.text.replaceAll(',', '.')) ?? 0.0;
                  double overtime = double.tryParse(overtimeCtrl.text.replaceAll(',', '.')) ?? 0.0;
                  
                  widget.onSave(WorkDay(
                    date: selectedDate,
                    isFullDay: isFullDay,
                    partialHours: partial,
                    overtimeHours: overtime,
                  ));
                  
                  // Reset dei campi e dello stato visivo degli errori
                  setState(() {
                    partialHoursCtrl.clear();
                    overtimeCtrl.clear();
                    isFullDay = true;
                  });
                  _formKey.currentState!.reset();
                }
              },
              child: const Text('Salva Giornata'),
            )
          ],
        ),
      ),
    );
  }
}
// --- TAB 2: RIEPILOGO MESE (CON ELIMINAZIONE) ---
class SummaryTab extends StatefulWidget {
  final List<WorkDay> workDays;
  final double dailyPay;
  final double overtimePercentage;
  final Function(WorkDay) onDelete; // <-- Riceve la funzione di eliminazione

  const SummaryTab({
    Key? key, 
    required this.workDays, 
    required this.dailyPay, 
    required this.overtimePercentage,
    required this.onDelete, // <-- Richiesto nel costruttore
  }) : super(key: key);

  @override
  State<SummaryTab> createState() => _SummaryTabState();
}

class _SummaryTabState extends State<SummaryTab> {
  DateTime _viewingDate = DateTime.now();

  double _calculateDayPay(WorkDay day) {
    double total = 0.0;
    bool isSaturday = day.date.weekday == DateTime.saturday;
    
    if (day.isFullDay) {
      total += widget.dailyPay;
    } else {
      double hourlyRate = isSaturday ? (widget.dailyPay / 6) : (widget.dailyPay / 8);
      total += day.partialHours * hourlyRate;
    }

    if (day.overtimeHours > 0) {
      double baseHourly = widget.dailyPay / 8;
      double overtimeRate = baseHourly + (baseHourly * (widget.overtimePercentage / 100));
      total += day.overtimeHours * overtimeRate;
    }

    return total;
  }

  // Mostra un pop-up di conferma prima di procedere all'eliminazione
  Future<void> _showDeleteDialog(BuildContext context, WorkDay day) async {
    return showDialog<void>(
      context: context,
      builder: (BuildContext context) {
        return AlertDialog(
          title: const Text('Conferma eliminazione'),
          content: Text('Vuoi davvero eliminare la giornata del ${DateFormat('dd/MM/yyyy').format(day.date)}?'),
          actions: <Widget>[
            TextButton(
              child: const Text('Annulla'),
              onPressed: () => Navigator.of(context).pop(),
            ),
            TextButton(
              child: const Text('Elimina', style: TextStyle(color: Colors.red)),
              onPressed: () {
                widget.onDelete(day); // Chiama la funzione di eliminazione passata dal padre
                Navigator.of(context).pop(); // Chiude il pop-up
              },
            ),
          ],
        );
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    List<WorkDay> filteredDays = widget.workDays.where((d) => 
      d.date.month == _viewingDate.month && d.date.year == _viewingDate.year
    ).toList();

    double monthlyTotal = 0.0;
    for (var day in filteredDays) {
      monthlyTotal += _calculateDayPay(day);
    }

    filteredDays.sort((a, b) => b.date.compareTo(a.date));

    return Padding(
      padding: const EdgeInsets.all(16.0),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              IconButton(
                icon: const Icon(Icons.arrow_back_ios),
                onPressed: () => setState(() => _viewingDate = DateTime(_viewingDate.year, _viewingDate.month - 1)),
              ),
              Text(
                DateFormat('MMMM yyyy', 'it_IT').format(_viewingDate).toUpperCase(),
                style: const TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
              ),
              IconButton(
                icon: const Icon(Icons.arrow_forward_ios),
                onPressed: () => setState(() => _viewingDate = DateTime(_viewingDate.year, _viewingDate.month + 1)),
              ),
            ],
          ),
          const SizedBox(height: 8),
          Card(
            color: Colors.blue.shade50,
            child: Padding(
              padding: const EdgeInsets.all(24.0),
              child: Column(
                children: [
                  Text('Stipendio Totale Mese', style: Theme.of(context).textTheme.titleLarge),
                  const SizedBox(height: 16),
                  Text(
                    '€ ${monthlyTotal.toStringAsFixed(2)}',
                    style: const TextStyle(fontSize: 40, fontWeight: FontWeight.bold, color: Colors.blue),
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 16),
          const Text('Dettaglio Giornate del Mese:', style: TextStyle(fontWeight: FontWeight.bold)),
          Expanded(
            child: filteredDays.isEmpty
                ? const Center(child: Text('Nessuna giornata registrata in questo mese.'))
                : ListView.builder(
                    itemCount: filteredDays.length,
                    itemBuilder: (context, index) {
                      WorkDay day = filteredDays[index];
                      double dayPay = _calculateDayPay(day);
                      
                      return ListTile(
                        leading: const Icon(Icons.check_circle_outline, color: Colors.green),
                        title: Text(DateFormat('dd/MM/yyyy', 'it_IT').format(day.date)),
                        subtitle: Text(day.isFullDay 
                          ? 'Intera + ${day.overtimeHours}h extra' 
                          : '${day.partialHours}h parziali + ${day.overtimeHours}h extra'),
                        // Aggiungiamo il cestino a destra del ListTile, avvolto in una riga per fare spazio alla paga
                        trailing: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Text('€ ${dayPay.toStringAsFixed(2)}', 
                              style: const TextStyle(fontWeight: FontWeight.bold)),
                            const SizedBox(width: 8),
                            IconButton(
                              icon: const Icon(Icons.delete, color: Colors.redAccent),
                              onPressed: () => _showDeleteDialog(context, day),
                            ),
                          ],
                        ),
                      );
                    },
                  ),
          )
        ],
      ),
    );
  }
}

// --- TAB 3: IMPOSTAZIONI (CON PULSANTI BACKUP) ---
// --- TAB 3: IMPOSTAZIONI (VERSIONE CORRETTA) ---
class SettingsTab extends StatefulWidget {
  final double dailyPay;
  final double overtimePercentage;
  final Function(double, double) onSave;
  final VoidCallback onExportBackup;
  final VoidCallback onImportBackup;

  const SettingsTab({
    Key? key, 
    required this.dailyPay, 
    required this.overtimePercentage, 
    required this.onSave,
    required this.onExportBackup,
    required this.onImportBackup,
  }) : super(key: key);

  @override
  _SettingsTabState createState() => _SettingsTabState();
}

class _SettingsTabState extends State<SettingsTab> {
  late TextEditingController payCtrl;
  late TextEditingController overtimeCtrl;

  @override
  void initState() {
    super.initState();
    payCtrl = TextEditingController(text: widget.dailyPay > 0 ? widget.dailyPay.toString() : '');
    overtimeCtrl = TextEditingController(text: widget.overtimePercentage > 0 ? widget.overtimePercentage.toString() : '');
  }

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.all(16.0),
      child: ListView(
        children: [
          TextField(
            controller: payCtrl,
            decoration: const InputDecoration(
              labelText: 'Paga Base Giornaliera (€)',
              border: OutlineInputBorder(),
            ),
            keyboardType: const TextInputType.numberWithOptions(decimal: true),
          ),
          const SizedBox(height: 16),
          TextField(
            controller: overtimeCtrl,
            decoration: const InputDecoration(
              labelText: 'Maggiorazione Straordinari (%)',
              helperText: 'Es. 15 per indicare il +15%',
              border: OutlineInputBorder(),
            ),
            keyboardType: const TextInputType.numberWithOptions(decimal: true),
          ),
          const SizedBox(height: 24),
          ElevatedButton(
            onPressed: () {
              double pay = double.tryParse(payCtrl.text) ?? 0.0;
              double ovt = double.tryParse(overtimeCtrl.text) ?? 0.0;
              widget.onSave(pay, ovt);
              ScaffoldMessenger.of(context).showSnackBar(
                const SnackBar(content: Text('Impostazioni salvate!')),
              );
            },
            child: const Text('Salva Impostazioni'),
          ),
          
          const SizedBox(height: 16),
          const Divider(),
          const SizedBox(height: 16),
          
          Text('Sicurezza e Dati', style: Theme.of(context).textTheme.titleMedium),
          const SizedBox(height: 12),
          
          // Qui usiamo correttamente "widget." perché siamo nello State
          OutlinedButton.icon(
            onPressed: widget.onExportBackup,
            icon: const Icon(Icons.upload_file),
            label: const Text('Esporta Backup Dati'),
          ),
          const SizedBox(height: 12),
          
          OutlinedButton.icon(
            onPressed: widget.onImportBackup,
            icon: const Icon(Icons.download),
            label: const Text('Ripristina da File Backup'),
            style: OutlinedButton.styleFrom(
              foregroundColor: Colors.orange.shade800,
              side: BorderSide(color: Colors.orange.shade300),
            ),
          ),
        ],
      ),
    );
  }
}