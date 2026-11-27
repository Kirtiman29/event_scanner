<?php
// Replacement for events/checkin.php from the supplied backend ZIP.
header('Access-Control-Allow-Origin: *');
header('Content-Type: application/json; charset=UTF-8');
header('Access-Control-Allow-Methods: POST, OPTIONS');
header('Access-Control-Allow-Headers: Content-Type, Accept');

function sendCheckinResponse($status, $payload) {
    http_response_code($status);
    echo json_encode($payload, JSON_UNESCAPED_UNICODE | JSON_INVALID_UTF8_SUBSTITUTE);
    exit;
}

if ($_SERVER['REQUEST_METHOD'] === 'OPTIONS') {
    http_response_code(204);
    exit;
}
if ($_SERVER['REQUEST_METHOD'] !== 'POST') {
    header('Allow: POST, OPTIONS');
    sendCheckinResponse(405, ['success' => false, 'message' => 'Method Not Allowed. Use POST.']);
}

$data = json_decode(file_get_contents('php://input'), true);
$registrationId = is_array($data) ? ($data['registrationId'] ?? $data['reg_id'] ?? '') : '';
if (!is_string($registrationId) || trim($registrationId) === '') {
    sendCheckinResponse(400, [
        'success' => false,
        'message' => 'Incomplete request parameters. registrationId is required.'
    ]);
}
$registrationId = trim($registrationId);
$eventId = null;
$dateOfEvent = null;

function logScanAttempt($pdo, $registrationId, $eventId, $dateOfEvent, $status, $reason) {
    try {
        $stmt = $pdo->prepare('INSERT INTO scan_logs
            (registration_id, event_id, date_of_event, status, reason, logged_at)
            VALUES (?, ?, ?, ?, ?, NOW())');
        $stmt->execute([$registrationId, $eventId, $dateOfEvent, $status, $reason]);
    } catch (Throwable $error) {
        // As in the original backend, a logging failure must not undo attendance.
        error_log('Check-in scan log failure: ' . $error->getMessage());
    }
}

try {
    require __DIR__ . '/db.php';
    $pdo->setAttribute(PDO::ATTR_ERRMODE, PDO::ERRMODE_EXCEPTION);
    // Same table definition used by the supplied checkin.php and log_scan_api.php.
    $pdo->exec('CREATE TABLE IF NOT EXISTS scan_logs (
        id INT AUTO_INCREMENT PRIMARY KEY,
        registration_id VARCHAR(255) NULL,
        event_id VARCHAR(255) NULL,
        date_of_event VARCHAR(100) NULL,
        status VARCHAR(50), reason TEXT,
        logged_at DATETIME DEFAULT CURRENT_TIMESTAMP
    )');

    $pdo->beginTransaction();
    // Lock the ticket until the decision is committed, including across gates.
    $stmt = $pdo->prepare('SELECT a.*, e.title AS event_title,
        e.start_date AS event_start_day, e.end_date AS event_end_day,
        e.month_year AS event_month_year
        FROM attendees a JOIN events e ON a.event_id = e.id
        WHERE a.registration_id = ? FOR UPDATE');
    $stmt->execute([$registrationId]);
    $attendee = $stmt->fetch(PDO::FETCH_ASSOC);

    if (!$attendee) {
        $pdo->rollBack();
        $message = 'Invalid Ticket. Registration record not found.';
        logScanAttempt($pdo, $registrationId, null, null, 'FAILED_INVALID', $message);
        sendCheckinResponse(404, ['success' => false, 'message' => $message]);
    }

    // These values come from the ticket's database event, never from the phone.
    $eventId = $attendee['event_id'];
    // The supplied schema stores day numbers + month_year, not a DATE column.
    $dateOfEvent = trim($attendee['event_start_day'] . '-' .
        $attendee['event_end_day'] . ' ' . $attendee['event_month_year']);
    $duplicate = $attendee['status'] === 'CHECKED_IN';

    if (!$duplicate) {
        $update = $pdo->prepare("UPDATE attendees
            SET status = 'CHECKED_IN', checked_in_at = NOW()
            WHERE registration_id = ? AND event_id = ?
              AND (status IS NULL OR status <> 'CHECKED_IN')");
        $update->execute([$registrationId, $eventId]);
        if ($update->rowCount() !== 1) {
            throw new RuntimeException('Expected exactly one ticket to be updated.');
        }
        $timestamp = $pdo->prepare('SELECT checked_in_at FROM attendees
            WHERE registration_id = ? AND event_id = ?');
        $timestamp->execute([$registrationId, $eventId]);
        $attendee['checked_in_at'] = $timestamp->fetchColumn();
    }
    $pdo->commit();

    $message = $duplicate ? 'Attendance already logged previously.' : 'Attendance verified successfully.';
    logScanAttempt($pdo, $registrationId, $eventId, $dateOfEvent,
        $duplicate ? 'ALREADY_VERIFIED' : 'SUCCESS', $message);
    sendCheckinResponse($duplicate ? 409 : 200, [
        'success' => !$duplicate,
        'message' => $message,
        'attendeeName' => $attendee['full_name'],
        'eventTitle' => $attendee['event_title'],
        'checkedInAt' => $attendee['checked_in_at']
    ]);
} catch (Throwable $error) {
    if (isset($pdo) && $pdo instanceof PDO && $pdo->inTransaction()) {
        $pdo->rollBack();
    }
    error_log('Check-in failure: ' . $error->getMessage());
    if (isset($pdo) && $pdo instanceof PDO) {
        logScanAttempt($pdo, $registrationId, $eventId, $dateOfEvent, 'ERROR', 'Internal server processing error.');
    }
    sendCheckinResponse(500, ['success' => false, 'message' => 'Internal server processing error.']);
}
