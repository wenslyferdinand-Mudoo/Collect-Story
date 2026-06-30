import 'package:flutter/material.dart';

class QuizScreen extends StatefulWidget {
  const QuizScreen({
    super.key,
    required this.contentId,
  });
  final String contentId;

  @override
  State<QuizScreen> createState() => _QuizScreenState();
}

class _QuizScreenState extends State<QuizScreen> {
  int currentQuestion = 1;
  int totalQuestions = 5;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: Text('Quiz $currentQuestion/$totalQuestions'),
      ),
      body: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            LinearProgressIndicator(
              value: currentQuestion / totalQuestions,
            ),
            const SizedBox(height: 24),
            Text(
              'Question pour Content #${widget.contentId}',
              style: Theme.of(context).textTheme.headlineSmall,
            ),
            const SizedBox(height: 16),
            Text(
              'Quelle est la réponse correcte ?',
              style: Theme.of(context).textTheme.bodyLarge,
            ),
            const SizedBox(height: 24),
            ...List.generate(
              4,
              (index) => Padding(
                padding: const EdgeInsets.only(bottom: 8),
                child: ElevatedButton(
                  onPressed: () {
                    setState(() {
                      if (currentQuestion < totalQuestions) {
                        currentQuestion++;
                      } else {
                        Navigator.pop(context);
                      }
                    });
                  },
                  child: Text('Option ${index + 1}'),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
