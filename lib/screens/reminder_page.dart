import 'package:flutter/material.dart';

import '../models/reminder_model.dart';
import '../providers/storage_services.dart';

class ReminderScreen extends StatefulWidget {
  const ReminderScreen({super.key});

  @override
  State<ReminderScreen> createState() =>
      _ReminderScreenState();
}

class _ReminderScreenState
    extends State<ReminderScreen> {

  TextEditingController medicineController =
      TextEditingController();

  TextEditingController timeController =
      TextEditingController();

  List<String> selectedDays = [];

  Future saveData() async {

    bool? result =
        await showDialog(
      context: context,

      builder: (_) => AlertDialog(
        title: const Text(
          "Want to save this config?",
        ),

        actions: [

          TextButton(
            onPressed: () {
              Navigator.pop(
                context,
                false,
              );
            },

            child: const Text("No"),
          ),

          TextButton(
            onPressed: () {
              Navigator.pop(
                context,
                true,
              );
            },

            child: const Text("Yes"),
          ),
        ],
      ),
    );

    if (result == true) {

      ReminderModel reminder =
          ReminderModel(
        medicine:
            medicineController.text,

        time:
            timeController.text,

        days:
            selectedDays,
      );

      await StorageService.saveReminder(
        reminder,
      );

      ScaffoldMessenger.of(context)
          .showSnackBar(
        const SnackBar(
          content:
              Text("Saved successfully"),
        ),
      );

      Navigator.pop(context);
    }
  }

  @override
  Widget build(BuildContext context) {

    return Scaffold(
      appBar: AppBar(
        title: const Text(
          "Reminder",
        ),
      ),

      body: Padding(
        padding:
            const EdgeInsets.all(16),

        child: Column(
          children: [

            TextField(
              controller:
                  medicineController,

              decoration:
                  const InputDecoration(
                labelText:
                    "Medicine",
              ),
            ),

            TextField(
              controller:
                  timeController,

              decoration:
                  const InputDecoration(
                labelText:
                    "Time",
              ),
            ),

            const SizedBox(
              height: 20,
            ),

            ElevatedButton(
              onPressed: saveData,

              child:
                  const Text("Save"),
            )
          ],
        ),
      ),
    );
  }
}