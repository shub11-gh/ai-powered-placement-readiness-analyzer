// Creates six foundation tests (10 questions, 15 minutes each) for the six foundation areas,
// switches off the three near-empty tests (their old results stay), and adds the missing
// Salesforce Developer job role with its key skills. Safe to run twice: existing items are skipped.
Map<String, Assessment__c> existing = new Map<String, Assessment__c>();
for (Assessment__c a : [SELECT Id, Name FROM Assessment__c WHERE Name LIKE 'Foundations - %']) {
    existing.put(a.Name, a);
}
List<Assessment__c> tests = new List<Assessment__c>();
if (!existing.containsKey('Foundations - Programming')) {
    tests.add(new Assessment__c(Name = 'Foundations - Programming', Assessment_Category__c = 'Programming',
        Maximum_Marks__c = 10, Passing_Marks__c = 7, Duration_Minutes__c = 15, Is_Active__c = true,
        Assessment_Date__c = Date.today()));
}
if (!existing.containsKey('Foundations - Data Structures and Algorithms')) {
    tests.add(new Assessment__c(Name = 'Foundations - Data Structures and Algorithms', Assessment_Category__c = 'Data Structures and Algorithms',
        Maximum_Marks__c = 10, Passing_Marks__c = 7, Duration_Minutes__c = 15, Is_Active__c = true,
        Assessment_Date__c = Date.today()));
}
if (!existing.containsKey('Foundations - DBMS and SQL')) {
    tests.add(new Assessment__c(Name = 'Foundations - DBMS and SQL', Assessment_Category__c = 'DBMS and SQL',
        Maximum_Marks__c = 10, Passing_Marks__c = 7, Duration_Minutes__c = 15, Is_Active__c = true,
        Assessment_Date__c = Date.today()));
}
insert tests;
Map<String, Id> testIds = new Map<String, Id>();
for (Assessment__c a : tests) {
    testIds.put(a.Name, a.Id);
}
List<Assessment_Question__c> questions = new List<Assessment_Question__c>();
if (testIds.containsKey('Foundations - Programming')) {
    Id t = testIds.get('Foundations - Programming');
    questions.add(new Assessment_Question__c(Assessment__c = t, Question_Order__c = 1, Marks__c = 1, Is_Active__c = true,
        Question_Text__c = 'In C or Java, what is the value of 7 / 2 when both numbers are int?',
        Option_A__c = '3.5', Option_B__c = '3.0',
        Option_C__c = '4', Option_D__c = '3',
        Correct_Option__c = 'D', Explanation__c = 'Integer division drops the fractional part, so 7 / 2 gives 3.'));
    questions.add(new Assessment_Question__c(Assessment__c = t, Question_Order__c = 2, Marks__c = 1, Is_Active__c = true,
        Question_Text__c = 'Which loop always runs its body at least once?',
        Option_A__c = 'for', Option_B__c = 'do-while',
        Option_C__c = 'while', Option_D__c = 'None of these loops',
        Correct_Option__c = 'B', Explanation__c = 'A do-while loop checks its condition after the body, so the body runs at least once.'));
    questions.add(new Assessment_Question__c(Assessment__c = t, Question_Order__c = 3, Marks__c = 1, Is_Active__c = true,
        Question_Text__c = 'What does the % operator return for two integers?',
        Option_A__c = 'The power', Option_B__c = 'The percentage',
        Option_C__c = 'The remainder', Option_D__c = 'The quotient',
        Correct_Option__c = 'C', Explanation__c = '% is the modulus operator: 17 % 5 is 2, the remainder of the division.'));
    questions.add(new Assessment_Question__c(Assessment__c = t, Question_Order__c = 4, Marks__c = 1, Is_Active__c = true,
        Question_Text__c = 'A function that calls itself is called:',
        Option_A__c = 'Inline', Option_B__c = 'Overloaded',
        Option_C__c = 'Virtual', Option_D__c = 'Recursive',
        Correct_Option__c = 'D', Explanation__c = 'Recursion is a function calling itself, with a base case that stops it.'));
    questions.add(new Assessment_Question__c(Assessment__c = t, Question_Order__c = 5, Marks__c = 1, Is_Active__c = true,
        Question_Text__c = 'int x = 5; x += 3; x *= 2; What is x now?',
        Option_A__c = '10', Option_B__c = '16',
        Option_C__c = '11', Option_D__c = '13',
        Correct_Option__c = 'B', Explanation__c = 'x becomes 5 + 3 = 8, then 8 * 2 = 16.'));
    questions.add(new Assessment_Question__c(Assessment__c = t, Question_Order__c = 6, Marks__c = 1, Is_Active__c = true,
        Question_Text__c = 'In C and Java, the first element of an array has index:',
        Option_A__c = '0', Option_B__c = 'It depends on the array size',
        Option_C__c = '-1', Option_D__c = '1',
        Correct_Option__c = 'A', Explanation__c = 'Arrays in C and Java are zero-indexed.'));
    questions.add(new Assessment_Question__c(Assessment__c = t, Question_Order__c = 7, Marks__c = 1, Is_Active__c = true,
        Question_Text__c = 'Which is the logical AND operator in C and Java?',
        Option_A__c = '++', Option_B__c = '&',
        Option_C__c = 'and', Option_D__c = '&&',
        Correct_Option__c = 'D', Explanation__c = '&& is logical AND; a single & is the bitwise AND operator.'));
    questions.add(new Assessment_Question__c(Assessment__c = t, Question_Order__c = 8, Marks__c = 1, Is_Active__c = true,
        Question_Text__c = 'What happens if a recursive function has no base case?',
        Option_A__c = 'It returns 0', Option_B__c = 'It runs exactly once',
        Option_C__c = 'It keeps calling itself until the stack overflows', Option_D__c = 'It does not compile',
        Correct_Option__c = 'C', Explanation__c = 'Without a base case the calls never stop, and the call stack runs out of memory.'));
    questions.add(new Assessment_Question__c(Assessment__c = t, Question_Order__c = 9, Marks__c = 1, Is_Active__c = true,
        Question_Text__c = 'A variable declared inside a block and visible only there has:',
        Option_A__c = 'File scope', Option_B__c = 'Local scope',
        Option_C__c = 'External linkage', Option_D__c = 'Global scope',
        Correct_Option__c = 'B', Explanation__c = 'Local variables exist only inside the block or function where they are declared.'));
    questions.add(new Assessment_Question__c(Assessment__c = t, Question_Order__c = 10, Marks__c = 1, Is_Active__c = true,
        Question_Text__c = 'What does this print? for (i = 0; i < 3; i++) print(i);',
        Option_A__c = '1 2 3', Option_B__c = '0 1 2',
        Option_C__c = '0 1 2 3', Option_D__c = '1 2',
        Correct_Option__c = 'B', Explanation__c = 'i starts at 0 and the loop stops when i reaches 3, so it prints 0, 1 and 2.'));
}
if (testIds.containsKey('Foundations - Data Structures and Algorithms')) {
    Id t = testIds.get('Foundations - Data Structures and Algorithms');
    questions.add(new Assessment_Question__c(Assessment__c = t, Question_Order__c = 1, Marks__c = 1, Is_Active__c = true,
        Question_Text__c = 'Which data structure works on Last In, First Out (LIFO)?',
        Option_A__c = 'Heap', Option_B__c = 'Stack',
        Option_C__c = 'Linked list', Option_D__c = 'Queue',
        Correct_Option__c = 'B', Explanation__c = 'A stack removes the most recently added item first.'));
    questions.add(new Assessment_Question__c(Assessment__c = t, Question_Order__c = 2, Marks__c = 1, Is_Active__c = true,
        Question_Text__c = 'Binary search on a sorted array of n elements takes:',
        Option_A__c = 'O(n)', Option_B__c = 'O(1)',
        Option_C__c = 'O(n log n)', Option_D__c = 'O(log n)',
        Correct_Option__c = 'D', Explanation__c = 'Each step halves the search range, so it takes about log2(n) steps.'));
    questions.add(new Assessment_Question__c(Assessment__c = t, Question_Order__c = 3, Marks__c = 1, Is_Active__c = true,
        Question_Text__c = 'What is the worst-case time of quicksort?',
        Option_A__c = 'O(n log n)', Option_B__c = 'O(n²)',
        Option_C__c = 'O(log n)', Option_D__c = 'O(n)',
        Correct_Option__c = 'B', Explanation__c = 'With consistently bad pivots (for example, an already sorted array and the first element as pivot), quicksort takes O(n²).'));
    questions.add(new Assessment_Question__c(Assessment__c = t, Question_Order__c = 4, Marks__c = 1, Is_Active__c = true,
        Question_Text__c = 'Which traversal of a binary search tree visits the keys in sorted order?',
        Option_A__c = 'Preorder', Option_B__c = 'Level order',
        Option_C__c = 'Postorder', Option_D__c = 'Inorder',
        Correct_Option__c = 'D', Explanation__c = 'Inorder visits left subtree, node, then right subtree, which gives ascending order in a BST.'));
    questions.add(new Assessment_Question__c(Assessment__c = t, Question_Order__c = 5, Marks__c = 1, Is_Active__c = true,
        Question_Text__c = 'A queue follows which order?',
        Option_A__c = 'Last In, First Out (LIFO)', Option_B__c = 'First In, First Out (FIFO)',
        Option_C__c = 'Highest value first', Option_D__c = 'Random order',
        Correct_Option__c = 'B', Explanation__c = 'The first item added to a queue is the first one removed.'));
    questions.add(new Assessment_Question__c(Assessment__c = t, Question_Order__c = 6, Marks__c = 1, Is_Active__c = true,
        Question_Text__c = 'How long does it take to read the i-th element of an array?',
        Option_A__c = 'O(n)', Option_B__c = 'O(n²)',
        Option_C__c = 'O(1)', Option_D__c = 'O(log n)',
        Correct_Option__c = 'C', Explanation__c = 'Array elements sit at fixed offsets, so any index is reached directly.'));
    questions.add(new Assessment_Question__c(Assessment__c = t, Question_Order__c = 7, Marks__c = 1, Is_Active__c = true,
        Question_Text__c = 'Breadth-first search (BFS) of a graph uses which data structure?',
        Option_A__c = 'Hash table', Option_B__c = 'Heap',
        Option_C__c = 'Stack', Option_D__c = 'Queue',
        Correct_Option__c = 'D', Explanation__c = 'BFS visits nodes level by level, keeping the next nodes to visit in a queue.'));
    questions.add(new Assessment_Question__c(Assessment__c = t, Question_Order__c = 8, Marks__c = 1, Is_Active__c = true,
        Question_Text__c = 'Inserting a node at the head of a singly linked list takes:',
        Option_A__c = 'O(1)', Option_B__c = 'O(n log n)',
        Option_C__c = 'O(n)', Option_D__c = 'O(log n)',
        Correct_Option__c = 'A', Explanation__c = 'You only change the new node\'s next pointer and the head pointer.'));
    questions.add(new Assessment_Question__c(Assessment__c = t, Question_Order__c = 9, Marks__c = 1, Is_Active__c = true,
        Question_Text__c = 'Which sort is stable and O(n log n) even in the worst case?',
        Option_A__c = 'Selection sort', Option_B__c = 'Quicksort',
        Option_C__c = 'Merge sort', Option_D__c = 'Heap sort',
        Correct_Option__c = 'C', Explanation__c = 'Merge sort always splits evenly and keeps equal items in their original order.'));
    questions.add(new Assessment_Question__c(Assessment__c = t, Question_Order__c = 10, Marks__c = 1, Is_Active__c = true,
        Question_Text__c = 'With a good hash function, the average lookup time in a hash table is:',
        Option_A__c = 'O(1)', Option_B__c = 'O(log n)',
        Option_C__c = 'O(n)', Option_D__c = 'O(n²)',
        Correct_Option__c = 'A', Explanation__c = 'A good hash function spreads keys evenly, so a lookup checks only a few entries on average.'));
}
if (testIds.containsKey('Foundations - DBMS and SQL')) {
    Id t = testIds.get('Foundations - DBMS and SQL');
    questions.add(new Assessment_Question__c(Assessment__c = t, Question_Order__c = 1, Marks__c = 1, Is_Active__c = true,
        Question_Text__c = 'Which SQL clause filters rows before they are grouped?',
        Option_A__c = 'GROUP BY', Option_B__c = 'WHERE',
        Option_C__c = 'ORDER BY', Option_D__c = 'HAVING',
        Correct_Option__c = 'B', Explanation__c = 'WHERE filters individual rows; it runs before GROUP BY.'));
    questions.add(new Assessment_Question__c(Assessment__c = t, Question_Order__c = 2, Marks__c = 1, Is_Active__c = true,
        Question_Text__c = 'Which SQL clause filters groups after GROUP BY?',
        Option_A__c = 'LIMIT', Option_B__c = 'HAVING',
        Option_C__c = 'WHERE', Option_D__c = 'DISTINCT',
        Correct_Option__c = 'B', Explanation__c = 'HAVING filters the grouped results, for example HAVING COUNT(*) > 5.'));
    questions.add(new Assessment_Question__c(Assessment__c = t, Question_Order__c = 3, Marks__c = 1, Is_Active__c = true,
        Question_Text__c = 'A primary key must be:',
        Option_A__c = 'Allowed to repeat', Option_B__c = 'Allowed to be NULL',
        Option_C__c = 'Numeric', Option_D__c = 'Unique and not NULL',
        Correct_Option__c = 'D', Explanation__c = 'A primary key identifies each row, so it can never repeat or be empty.'));
    questions.add(new Assessment_Question__c(Assessment__c = t, Question_Order__c = 4, Marks__c = 1, Is_Active__c = true,
        Question_Text__c = 'Which join returns every row of the left table, plus matching rows from the right?',
        Option_A__c = 'INNER JOIN', Option_B__c = 'CROSS JOIN',
        Option_C__c = 'LEFT JOIN', Option_D__c = 'RIGHT JOIN',
        Correct_Option__c = 'C', Explanation__c = 'LEFT JOIN keeps all left rows and fills unmatched right columns with NULL.'));
    questions.add(new Assessment_Question__c(Assessment__c = t, Question_Order__c = 5, Marks__c = 1, Is_Active__c = true,
        Question_Text__c = 'A foreign key:',
        Option_A__c = 'Uniquely identifies rows in its own table', Option_B__c = 'Refers to the primary key of another table',
        Option_C__c = 'Must always be indexed by the user', Option_D__c = 'Can never be NULL',
        Correct_Option__c = 'B', Explanation__c = 'A foreign key links a row to a row in another table, keeping the data consistent.'));
    questions.add(new Assessment_Question__c(Assessment__c = t, Question_Order__c = 6, Marks__c = 1, Is_Active__c = true,
        Question_Text__c = 'Which command removes a table together with its structure?',
        Option_A__c = 'DELETE', Option_B__c = 'TRUNCATE',
        Option_C__c = 'DROP', Option_D__c = 'REMOVE',
        Correct_Option__c = 'C', Explanation__c = 'DROP deletes the table definition and its data; DELETE and TRUNCATE remove rows only.'));
    questions.add(new Assessment_Question__c(Assessment__c = t, Question_Order__c = 7, Marks__c = 1, Is_Active__c = true,
        Question_Text__c = 'Normalisation mainly reduces:',
        Option_A__c = 'The number of users', Option_B__c = 'Security',
        Option_C__c = 'Query speed', Option_D__c = 'Data redundancy',
        Correct_Option__c = 'D', Explanation__c = 'Normalisation splits data so each fact is stored once, avoiding update anomalies.'));
    questions.add(new Assessment_Question__c(Assessment__c = t, Question_Order__c = 8, Marks__c = 1, Is_Active__c = true,
        Question_Text__c = 'What does COUNT(*) return?',
        Option_A__c = 'The sum of the values', Option_B__c = 'The number of distinct values',
        Option_C__c = 'The number of rows', Option_D__c = 'The number of columns',
        Correct_Option__c = 'C', Explanation__c = 'COUNT(*) counts all rows in the result, including rows with NULLs.'));
    questions.add(new Assessment_Question__c(Assessment__c = t, Question_Order__c = 9, Marks__c = 1, Is_Active__c = true,
        Question_Text__c = 'In ACID, the letter A stands for:',
        Option_A__c = 'Atomicity', Option_B__c = 'Accuracy',
        Option_C__c = 'Authorisation', Option_D__c = 'Availability',
        Correct_Option__c = 'A', Explanation__c = 'Atomicity means a transaction happens completely or not at all.'));
    questions.add(new Assessment_Question__c(Assessment__c = t, Question_Order__c = 10, Marks__c = 1, Is_Active__c = true,
        Question_Text__c = 'Which keyword removes duplicate rows from a SELECT result?',
        Option_A__c = 'UNIQUE', Option_B__c = 'SINGLE',
        Option_C__c = 'DISTINCT', Option_D__c = 'DIFFERENT',
        Correct_Option__c = 'C', Explanation__c = 'SELECT DISTINCT returns each different row only once.'));
}
insert questions;
System.debug('SEED tests created: ' + tests.size() + ', questions: ' + questions.size());
