/// Example programs, available from the menu.
library;

import '../app/i18n.dart';
import 'program.dart';

class Example {
  const Example(this.it, this.en, this.descIt, this.descEn, this.build);
  final String it, en, descIt, descEn;
  final Program Function() build;
  String get title => tr(it, en);
  String get description => tr(descIt, descEn);
}

Program _p(String name, String about, List<Node> body) =>
    Program(attributes: {'name': name, 'authors': '', 'about': about}, body: body);

Program guessNumber() => _p('Indovina il numero', 'Esempio con il ciclo Mentre', [
      CommentNode(text: 'Il computer pensa un numero da 1 a 100: indovinarlo con meno tentativi possibile.'),
      DeclareNode(names: 'segreto', type: VType.integer),
      DeclareNode(names: 'tentativo', type: VType.integer),
      DeclareNode(names: 'tentativi', type: VType.integer),
      AssignNode(variable: 'segreto', expression: 'Random(100) + 1'),
      AssignNode(variable: 'tentativi', expression: '1'),
      OutputNode(expression: '"Ho pensato un numero da 1 a 100. Quale?"'),
      InputNode(variable: 'tentativo'),
      WhileNode(expression: 'tentativo != segreto', body: [
        IfNode(expression: 'tentativo < segreto', thenBody: [
          OutputNode(expression: '"Troppo piccolo, riprova"'),
        ], elseBody: [
          OutputNode(expression: '"Troppo grande, riprova"'),
        ]),
        InputNode(variable: 'tentativo'),
        AssignNode(variable: 'tentativi', expression: 'tentativi + 1'),
      ]),
      OutputNode(expression: '"Indovinato in " & tentativi & " tentativi!"'),
    ]);

Program timesTable() => _p('Tabellina', 'Esempio con il ciclo Per', [
      DeclareNode(names: 'n', type: VType.integer),
      DeclareNode(names: 'i', type: VType.integer),
      OutputNode(expression: '"Quale tabellina vuoi?"'),
      InputNode(variable: 'n'),
      ForNode(variable: 'i', start: '1', end: '10', body: [
        OutputNode(expression: 'n & " x " & i & " = " & n * i'),
      ]),
    ]);

Program sumUntilZero() => _p('Somma fino a zero', 'Esempio con il ciclo Fai-Mentre', [
      DeclareNode(names: 'numero', type: VType.integer),
      DeclareNode(names: 'somma', type: VType.integer),
      AssignNode(variable: 'somma', expression: '0'),
      DoNode(expression: 'numero != 0', body: [
        OutputNode(expression: '"Scrivi un numero (0 per finire)"'),
        InputNode(variable: 'numero'),
        AssignNode(variable: 'somma', expression: 'somma + numero'),
      ]),
      OutputNode(expression: '"La somma è " & somma'),
    ]);

const examples = <Example>[
  Example('Indovina il numero', 'Guess the number', 'Ciclo Mentre e Se', 'While loop and If', guessNumber),
  Example('Tabellina', 'Times table', 'Ciclo Per', 'For loop', timesTable),
  Example('Somma fino a zero', 'Sum until zero', 'Ciclo Fai-Mentre', 'Do-While loop', sumUntilZero),
];
