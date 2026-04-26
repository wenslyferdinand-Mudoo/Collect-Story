import 'package:flutter/material.dart';

class AddToCollectionScreen extends StatelessWidget {

  const AddToCollectionScreen({
    super.key,
    this.content,
  });
  final dynamic content;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Ajouter à ma collection'),
      ),
      body: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'Content: ${content ?? "N/A"}',
              style: Theme.of(context).textTheme.titleLarge,
            ),
            const SizedBox(height: 24),
            ElevatedButton(
              onPressed: () {
                // TODO: Add to collection
                Navigator.pop(context);
              },
              child: const Text('Confirmer l\'ajout'),
            ),
          ],
        ),
      ),
    );
  }
}
