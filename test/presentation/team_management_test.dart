import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:seller_hub/core/network/api_client.dart';
import 'package:seller_hub/core/network/api_exception.dart';
import 'package:seller_hub/data/services/access_management_api_service.dart';
import 'package:seller_hub/logic/access/access_management_bloc.dart';
import 'package:seller_hub/domain/entities/auth_session.dart';
import 'package:seller_hub/domain/repositories/auth_repository.dart';
import 'package:seller_hub/logic/auth/auth_bloc.dart';
import 'package:seller_hub/logic/auth/auth_event.dart';
import 'package:seller_hub/presentation/dashboard/views/access_management_view.dart';

class _FakeApi implements AccessManagementApiService {
  String error = '';
  String? deleteError;
  final deleted = <String>[];

  @override
  ApiClient get apiClient => throw UnimplementedError();

  @override
  Future<Map<String, dynamic>> createStaffAccount(Map<String, dynamic> body) async =>
      throw ApiException(message: error, statusCode: 409);

  @override
  Future<Map<String, dynamic>> updateStaffProfile(String id, Map<String, dynamic> body) async =>
      throw ApiException(message: error, statusCode: 409);

  @override
  Future<void> deleteStaffAccount(String id) async {
    if (deleteError != null) throw ApiException(message: deleteError!, statusCode: 404);
    deleted.add(id);
  }

  @override
  Future<List<Map<String, dynamic>>> getRoles() async => [];

  @override
  Future<List<Map<String, dynamic>>> getStaff({String? query, String? role, String? status}) async => [
        if (!deleted.contains('1')) {'id': '1', 'fullName': 'Asha Rao', 'email': 'asha@example.com', 'phoneNumber': '9000000001', 'role': 'ROLE_MARKETING', 'active': true},
      ];

  @override
  Future<Map<String, dynamic>> getPermissionsCatalog() async => {};

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _FakeAuthRepository implements AuthRepository {
  @override
  Future<AuthSession?> checkAuthStatus() async => const AuthSession(
        userId: 'admin',
        phoneNumber: '9000000000',
        role: 'ROLE_ADMIN',
        accessToken: 'a',
        refreshToken: 'r',
        tokenType: 'Bearer',
        expiresInMs: 86400000,
        isProfileComplete: true,
      );

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

Finder _fieldError(String label, String error) => find.byWidgetPredicate((w) =>
    w is TextField && w.decoration?.labelText == label && w.decoration?.errorText == error);

Future<_FakeApi> _pumpView(WidgetTester tester) async {
  tester.view.physicalSize = const Size(1920, 1080);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  final api = _FakeApi();
  await tester.pumpWidget(MultiBlocProvider(
    providers: [
      BlocProvider(create: (_) => AuthBloc(authRepository: _FakeAuthRepository())..add(CheckAuthStatus()), lazy: false),
      BlocProvider(create: (_) => AccessManagementBloc(api: api)),
    ],
    child: const MaterialApp(home: Scaffold(body: AccessManagementView())),
  ));
  await tester.pumpAndSettle();
  return api;
}

Future<void> _submitNewStaff(WidgetTester tester) async {
  await tester.tap(find.text('Add Staff'));
  await tester.pumpAndSettle();
  await tester.enterText(find.widgetWithText(TextField, 'Full Name *'), 'test');
  await tester.enterText(find.widgetWithText(TextField, 'Work Email *'), 'test@example.com');
  await tester.tap(find.text('Create Staff'));
  await tester.pumpAndSettle();
}

void main() {
  test('ApiException prints only text meant for people', () {
    const conflict = ApiException(message: 'An account with this email already exists', statusCode: 409);
    expect('$conflict', 'An account with this email already exists');

    const invalid = ValidationException(
      message: 'Validation failed for one or more fields',
      validationErrors: {'phoneNumber': 'must be 10 digits', 'email': 'Email is not valid'},
    );
    expect('$invalid', 'Phone number: must be 10 digits; Email is not valid');
  });

  testWidgets('create staff shows a taken email on the email field until it is edited', (tester) async {
    const taken = 'An account with this email already exists';
    final api = await _pumpView(tester);
    api.error = taken;
    await _submitNewStaff(tester);

    expect(_fieldError('Work Email *', taken), findsOneWidget);
    expect(find.byType(SnackBar), findsNothing);

    await tester.enterText(find.widgetWithText(TextField, 'Work Email *'), 'other@example.com');
    await tester.pumpAndSettle();
    expect(find.text(taken), findsNothing);
  });

  testWidgets('create staff shows a taken phone number on the phone field', (tester) async {
    const taken = 'An account with this phone number already exists';
    final api = await _pumpView(tester);
    api.error = taken;
    await _submitNewStaff(tester);

    expect(_fieldError('Phone Number', taken), findsOneWidget);
  });

  testWidgets('create staff shows any other error inside the dialog', (tester) async {
    const other = 'The request conflicts with an existing record.';
    final api = await _pumpView(tester);
    api.error = other;
    await _submitNewStaff(tester);

    expect(find.descendant(of: find.byType(AlertDialog), matching: find.text(other)), findsOneWidget);
  });

  testWidgets('edit staff shows a taken phone number on the phone field', (tester) async {
    const taken = 'An account with this phone number already exists';
    final api = await _pumpView(tester);
    api.error = taken;
    await tester.tap(find.text('Edit').first);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Save Changes'));
    await tester.pumpAndSettle();

    expect(_fieldError('Phone Number', taken), findsOneWidget);
  });

  testWidgets('delete staff asks first, then removes the person', (tester) async {
    final api = await _pumpView(tester);
    await tester.tap(find.text('Delete'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Cancel'));
    await tester.pumpAndSettle();
    expect(api.deleted, isEmpty);

    await tester.tap(find.text('Delete'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Delete Staff'));
    await tester.pumpAndSettle();
    expect(api.deleted, ['1']);
    expect(find.text('asha@example.com'), findsNothing);
  });

  testWidgets('delete staff keeps the dialog open and shows why it failed', (tester) async {
    final api = await _pumpView(tester);
    api.deleteError = 'Staff account not found';
    await tester.tap(find.text('Delete'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Delete Staff'));
    await tester.pumpAndSettle();
    expect(find.descendant(of: find.byType(AlertDialog), matching: find.text('Staff account not found')), findsOneWidget);
  });
}
