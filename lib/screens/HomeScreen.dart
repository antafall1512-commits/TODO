import 'package:connectivity_plus/connectivity_plus.dart';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:geolocator/geolocator.dart';
import 'package:weather/weather.dart';
import 'dart:io';
import '../services/ConnectivityService.dart';
import 'LoginScreen.dart';
import 'package:fluttertoast/fluttertoast.dart';
import 'package:intl/intl.dart';
import '../providers/AuthProvider.dart';
import '../providers/TodoProvider.dart';
import '../models/Todo.dart';

class HomeScreen extends StatefulWidget {
  const HomeScreen({super.key});

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> {
  final ConnectivityService _connectivity = ConnectivityService();
  final String weatherApiKey = '5a1ae0c78aa66eed9c07828b7056f285';
  Position? _currentPosition;

  @override
  void initState() {
    super.initState();
    _initConnectivityListener();
    _loadInitialData();
    _loadLocation();
  }

  void _initConnectivityListener() {
    _connectivity.connectivityStream.listen((event) {
      if (event == ConnectivityResult.mobile ||
          event == ConnectivityResult.wifi) {
        _syncTodos();
      }
    });
  }

  void _loadInitialData() {
    final authProvider = context.read<AuthProvider>();
    if (authProvider.currentUser != null) {
      context.read<TodoProvider>().fetchTodos(
        accountId: authProvider.currentUser!.id!,
      );
    }
  }

  Future<void> _loadLocation() async {
    try {
      final position = await _getLocation();
      setState(() => _currentPosition = position);
    } catch (e) {
      _showErrorToast('Erreur de localisation: $e');
    }
  }

  Future<Position> _getLocation() async {
    debugPrint('HomeScreen: Récupération de la localisation');
    bool serviceEnabled = await Geolocator.isLocationServiceEnabled();
    if (!serviceEnabled) {
      throw Exception('Service de localisation désactivé');
    }

    LocationPermission permission = await Geolocator.checkPermission();
    if (permission == LocationPermission.denied) {
      permission = await Geolocator.requestPermission();
      if (permission == LocationPermission.denied) {
        throw Exception('Permission de localisation refusée');
      }
    }
    if (permission == LocationPermission.deniedForever) {
      throw Exception('Permission de localisation refusée définitivement');
    }

    return await Geolocator.getCurrentPosition(
      desiredAccuracy: LocationAccuracy.high,
    );
  }

  Future<double> _getTemperature(Position position) async {
    debugPrint('HomeScreen: Récupération de la température');
    try {
      WeatherFactory wf = WeatherFactory(weatherApiKey);
      Weather weather = await wf.currentWeatherByLocation(
        position.latitude,
        position.longitude,
      );
      return weather.temperature!.celsius!;
    } catch (e) {
      debugPrint('HomeScreen: Erreur lors de la récupération de la météo: $e');
      throw Exception('Impossible de récupérer la température: $e');
    }
  }

  void _syncTodos() {
    final authProvider = context.read<AuthProvider>();
    final todoProvider = context.read<TodoProvider>();
    if (authProvider.currentUser != null) {
      todoProvider.syncTodos(authProvider.currentUser!.id!);
      Fluttertoast.showToast(msg: 'Synchronisation des tâches en cours');
    }
  }

  void _showTodoDialog(BuildContext context, {Todo? todo}) {
    final TextEditingController todoController = TextEditingController(
      text: todo?.todo,
    );
    bool done = todo?.done ?? false;

    showDialog(
      context: context,
      builder: (context) {
        return StatefulBuilder(
          builder: (context, setState) {
            return AlertDialog(
              title: Text(
                todo == null ? 'Ajouter une tâche' : 'Modifier la tâche',
                style: TextStyle(
                  color: Theme.of(context).primaryColor,
                  fontWeight: FontWeight.bold,
                ),
              ),
              content: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  TextField(
                    controller: todoController,
                    decoration: InputDecoration(
                      labelText: 'Tâche',
                      border: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(12),
                      ),
                      filled: true,
                      fillColor: Colors.grey[50],
                    ),
                  ),
                  const SizedBox(height: 16),
                  CheckboxListTile(
                    title: const Text('Accomplie'),
                    value: done,
                    onChanged: (value) {
                      setState(() => done = value!);
                    },
                    contentPadding: EdgeInsets.zero,
                  ),
                ],
              ),
              actions: [
                TextButton(
                  onPressed: () => Navigator.pop(context),
                  child: const Text('Annuler'),
                ),
                ElevatedButton(
                  onPressed: () {
                    if (todoController.text.isEmpty) {
                      Fluttertoast.showToast(msg: 'Veuillez entrer une tâche');
                      return;
                    }

                    final authProvider = context.read<AuthProvider>();
                    final newTodo = Todo(
                      id: todo?.id,
                      accountId: authProvider.currentUser!.id!,
                      date: DateTime.now().toIso8601String(),
                      todo: todoController.text,
                      done: done,
                    );

                    final todoProvider = context.read<TodoProvider>();
                    if (todo == null) {
                      todoProvider.addTodo(newTodo);
                      Fluttertoast.showToast(msg: 'Tâche ajoutée');
                    } else {
                      todoProvider.updateTodo(newTodo);
                      Fluttertoast.showToast(msg: 'Tâche modifiée');
                    }

                    Navigator.pop(context);
                  },
                  child: const Text('Enregistrer'),
                  style: ElevatedButton.styleFrom(
                    backgroundColor: Theme.of(context).primaryColor,
                    foregroundColor: Colors.white,
                  ),
                ),
              ],
            );
          },
        );
      },
    );
  }

  void _showErrorToast(String message) {
    Fluttertoast.showToast(
      msg: message,
      toastLength: Toast.LENGTH_LONG,
      gravity: ToastGravity.BOTTOM,
      backgroundColor: Colors.red,
      textColor: Colors.white,
    );
  }

  @override
  Widget build(BuildContext context) {
    final authProvider = context.watch<AuthProvider>();

    if (authProvider.currentUser == null) {
      Future.delayed(Duration.zero, () {
        Navigator.pushReplacement(
          context,
          MaterialPageRoute(builder: (_) => LoginScreen()),
        );
      });
      return const Scaffold(body: Center(child: CircularProgressIndicator()));
    }

    return Scaffold(
      appBar: _buildAppBar(context),
      body: Column(
        children: [
          _buildProfileSection(context),
          _buildSearchField(),
          Expanded(child: _buildTodoList()),
          _buildHistorySection(),
        ],
      ),
      floatingActionButton: FloatingActionButton(
        onPressed: () => _showTodoDialog(context),
        child: const Icon(Icons.add, size: 28),
        backgroundColor: Theme.of(context).primaryColor,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
      ),
    );
  }

  PreferredSizeWidget _buildAppBar(BuildContext context) {
    return AppBar(
      title: const Text(
        'Mes Tâches',
        style: TextStyle(fontWeight: FontWeight.bold),
      ),
      centerTitle: true,
      backgroundColor: Theme.of(context).primaryColor,
      foregroundColor: Colors.white,
      elevation: 4,
      actions: [
        IconButton(
          icon: const Icon(Icons.logout),
          onPressed: () async {
            await context.read<AuthProvider>().logout();
            Navigator.pushReplacement(
              context,
              MaterialPageRoute(builder: (_) => LoginScreen()),
            );
            Fluttertoast.showToast(msg: 'Déconnexion réussie');
          },
        ),
      ],
    );
  }

  Widget _buildProfileSection(BuildContext context) {
    final authProvider = context.watch<AuthProvider>();

    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        gradient: LinearGradient(
          colors: [
            Theme.of(context).primaryColor.withOpacity(0.8),
            Theme.of(context).primaryColor.withOpacity(0.4),
          ],
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
        ),
        borderRadius: BorderRadius.circular(20),
        boxShadow: [
          BoxShadow(
            color: Colors.grey.withOpacity(0.3),
            spreadRadius: 2,
            blurRadius: 5,
            offset: const Offset(0, 3),
          ),
        ],
      ),
      margin: const EdgeInsets.all(16),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [_buildProfileAvatar(authProvider), _buildWeatherInfo()],
      ),
    );
  }

  Widget _buildProfileAvatar(AuthProvider authProvider) {
    return GestureDetector(
      onTap: () async {
        await authProvider.pickProfilePhoto();
        Fluttertoast.showToast(msg: 'Photo de profil mise à jour');
      },
      child: CircleAvatar(
        radius: 35,
        backgroundImage:
            authProvider.profilePhotoPath != null
                ? FileImage(File(authProvider.profilePhotoPath!))
                : null,
        child:
            authProvider.profilePhotoPath == null
                ? const Icon(Icons.person, size: 35, color: Colors.white)
                : null,
        backgroundColor: Theme.of(context).primaryColor,
      ),
    );
  }

  Widget _buildWeatherInfo() {
    return _currentPosition != null
        ? FutureBuilder<double>(
          future: _getTemperature(_currentPosition!),
          builder: (context, snapshot) {
            if (snapshot.hasData) {
              return Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 12,
                  vertical: 8,
                ),
                decoration: BoxDecoration(
                  color: Colors.white.withOpacity(0.9),
                  borderRadius: BorderRadius.circular(20),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    const Icon(
                      Icons.thermostat,
                      color: Colors.orange,
                      size: 20,
                    ),
                    const SizedBox(width: 6),
                    Text(
                      '${snapshot.data!.toStringAsFixed(1)}°C',
                      style: const TextStyle(fontWeight: FontWeight.bold),
                    ),
                  ],
                ),
              );
            } else if (snapshot.hasError) {
              return const Chip(
                label: Text('Erreur météo'),
                backgroundColor: Colors.red,
                labelStyle: TextStyle(color: Colors.white),
              );
            }
            return const CircularProgressIndicator();
          },
        )
        : const Chip(
          label: Text('Localisation indisponible'),
          backgroundColor: Colors.grey,
          labelStyle: TextStyle(color: Colors.white),
        );
  }

  Widget _buildSearchField() {
    final todoProvider = context.watch<TodoProvider>();

    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
      child: TextField(
        onChanged: todoProvider.searchTodos,
        decoration: InputDecoration(
          labelText: 'Rechercher une tâche',
          border: OutlineInputBorder(
            borderRadius: BorderRadius.circular(15),
            borderSide: BorderSide(color: Theme.of(context).primaryColor),
          ),
          focusedBorder: OutlineInputBorder(
            borderRadius: BorderRadius.circular(15),
            borderSide: BorderSide(
              color: Theme.of(context).primaryColor,
              width: 2,
            ),
          ),
          prefixIcon: Icon(Icons.search, color: Theme.of(context).primaryColor),
          suffixIcon:
              todoProvider.searchQuery.isNotEmpty
                  ? IconButton(
                    icon: Icon(
                      Icons.clear,
                      color: Theme.of(context).primaryColor,
                    ),
                    onPressed: () => todoProvider.searchTodos(''),
                  )
                  : null,
        ),
      ),
    );
  }

  Widget _buildTodoList() {
    final todoProvider = context.watch<TodoProvider>();

    if (todoProvider.isLoading) {
      return const Center(child: CircularProgressIndicator());
    }

    if (todoProvider.errorMessage != null) {
      return Center(
        child: Text(
          todoProvider.errorMessage!,
          style: const TextStyle(color: Colors.red, fontSize: 16),
        ),
      );
    }

    if (todoProvider.filteredTodos.isEmpty) {
      return Center(
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(Icons.task, size: 60, color: Colors.grey[400]),
            const SizedBox(height: 16),
            const Text(
              'Aucune tâche trouvée',
              style: TextStyle(fontSize: 18, color: Colors.grey),
            ),
          ],
        ),
      );
    }

    return ListView.builder(
      itemCount: todoProvider.filteredTodos.length,
      itemBuilder:
          (context, index) => _buildTodoItem(todoProvider.filteredTodos[index]),
    );
  }

  Widget _buildTodoItem(Todo todo) {
    final todoProvider = context.read<TodoProvider>();

    return Dismissible(
      key: Key(todo.id.toString()),
      background: Container(
        color: Colors.red,
        alignment: Alignment.centerLeft,
        padding: const EdgeInsets.only(left: 20),
        child: const Icon(Icons.delete, color: Colors.white, size: 30),
      ),
      secondaryBackground: Container(
        color: Colors.red,
        alignment: Alignment.centerRight,
        padding: const EdgeInsets.only(right: 20),
        child: const Icon(Icons.delete, color: Colors.white, size: 30),
      ),
      confirmDismiss: (direction) async {
        return await showDialog(
          context: context,
          builder: (BuildContext context) {
            return AlertDialog(
              title: const Text("Confirmation"),
              content: const Text(
                "Êtes-vous sûr de vouloir supprimer cette tâche ?",
              ),
              actions: [
                TextButton(
                  onPressed: () => Navigator.of(context).pop(false),
                  child: const Text("Annuler"),
                ),
                TextButton(
                  onPressed: () => Navigator.of(context).pop(true),
                  child: const Text(
                    "Supprimer",
                    style: TextStyle(color: Colors.red),
                  ),
                ),
              ],
            );
          },
        );
      },
      onDismissed: (_) {
        todoProvider.deleteTodo(todo.id!, todo.accountId);
        Fluttertoast.showToast(msg: 'Tâche supprimée');
      },
      child: Container(
        margin: const EdgeInsets.symmetric(vertical: 6, horizontal: 16),
        decoration: BoxDecoration(
          boxShadow: [
            BoxShadow(
              color: Colors.grey.withOpacity(0.2),
              spreadRadius: 1,
              blurRadius: 5,
              offset: const Offset(0, 2),
            ),
          ],
          borderRadius: BorderRadius.circular(15),
        ),
        child: Card(
          elevation: 0,
          color: todo.done ? Colors.grey[100] : Colors.white,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(15),
          ),
          child: ListTile(
            leading: Checkbox(
              value: todo.done,
              onChanged: (_) => _toggleTodoStatus(todo),
              activeColor: Theme.of(context).primaryColor,
            ),
            title: Text(
              todo.todo,
              style: TextStyle(
                fontWeight: FontWeight.w500,
                decoration: todo.done ? TextDecoration.lineThrough : null,
                color: todo.done ? Colors.grey[600] : Colors.black87,
              ),
            ),
            subtitle: Text(
              DateFormat(
                'dd/MM/yyyy à HH:mm',
              ).format(DateTime.parse(todo.date)),
              style: TextStyle(
                color: todo.done ? Colors.grey[500] : Colors.grey[700],
                fontSize: 12,
              ),
            ),
            trailing: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                IconButton(
                  icon: Icon(Icons.edit, color: Theme.of(context).primaryColor),
                  onPressed: () => _showTodoDialog(context, todo: todo),
                ),
                IconButton(
                  icon: const Icon(Icons.delete, color: Colors.red),
                  onPressed: () {
                    showDialog(
                      context: context,
                      builder: (BuildContext context) {
                        return AlertDialog(
                          title: const Text("Confirmation"),
                          content: const Text(
                            "Êtes-vous sûr de vouloir supprimer cette tâche ?",
                          ),
                          actions: [
                            TextButton(
                              onPressed: () => Navigator.of(context).pop(),
                              child: const Text("Annuler"),
                            ),
                            TextButton(
                              onPressed: () {
                                todoProvider.deleteTodo(
                                  todo.id!,
                                  todo.accountId,
                                );
                                Navigator.of(context).pop();
                                Fluttertoast.showToast(msg: 'Tâche supprimée');
                              },
                              child: const Text(
                                "Supprimer",
                                style: TextStyle(color: Colors.red),
                              ),
                            ),
                          ],
                        );
                      },
                    );
                  },
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  void _toggleTodoStatus(Todo todo) {
    final updated = Todo(
      id: todo.id,
      accountId: todo.accountId,
      date: todo.date,
      todo: todo.todo,
      done: !todo.done,
    );
    context.read<TodoProvider>().updateTodo(updated);
  }

  Widget _buildHistorySection() {
    final todoProvider = context.watch<TodoProvider>();

    return ExpansionTile(
      title: const Text(
        'Historique des tâches accomplies',
        style: TextStyle(fontWeight: FontWeight.bold),
      ),
      children:
          todoProvider.history.isNotEmpty
              ? todoProvider.history
                  .map(
                    (todo) => ListTile(
                      title: Text(
                        todo.todo,
                        style: TextStyle(
                          decoration: TextDecoration.lineThrough,
                          color: Colors.grey[600],
                        ),
                      ),
                      subtitle: Text(
                        DateFormat(
                          'dd/MM/yyyy',
                        ).format(DateTime.parse(todo.date)),
                      ),
                      leading: const Icon(
                        Icons.check_circle,
                        color: Colors.green,
                      ),
                    ),
                  )
                  .toList()
              : [
                const ListTile(
                  title: Text('Aucune tâche accomplie'),
                  leading: Icon(Icons.history, color: Colors.grey),
                ),
              ],
    );
  }
}
