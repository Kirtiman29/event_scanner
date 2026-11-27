# Check-in backend replacement

This file repairs the mismatch between the supplied API specification (only
`registrationId` required) and the supplied ZIP's checkin.php (three required
fields). The Flutter app already posts `{"registrationId":"..."}`.

## Deploy

1. Back up the server's existing `events/checkin.php`.
2. Replace it with `backend/events/checkin.php` from this project.
3. Keep the server's existing `events/db.php` alongside it; do not change database credentials.
4. Run `php -l events/checkin.php` on the server before using it.

No live server file has been changed by creating this replacement.

The implementation uses the ZIP's actual schema: attendees.registration_id,
event_id, status, checked_in_at, full_name; events.id, title, start_date,
end_date, month_year; and the existing scan_logs columns. Event date is logged
as the stored day range plus month_year. No event/date input is required from
the app, and no event-date admission restriction is introduced.

Ticket validation and update run in a transaction with SELECT FOR UPDATE.
The attendees/events tables must use a transactional engine such as InnoDB;
registration_id must uniquely identify a ticket. Verify these prerequisites
on the deployment database. The successful response uses MySQL's saved timestamp.
Existing get_scan_logs.php and log_scan_api.php remain unchanged.

## Verify with dedicated test registrations

- POST `{}`: 400, registrationId required.
- POST a nonexistent registrationId: 404.
- POST a fresh test ticket: 200, attendee/event/time returned.
- POST the same ticket again: 409, original check-in timestamp returned.
- Send simultaneous requests for a fresh test ticket: one 200, one 409.
- GET checkin.php: 405. GET get_scan_logs.php: new success/duplicate logs appear.

Successful tests change attendance; use dedicated test tickets only.
PHP/MySQL runtime validation has not been performed in this workspace.
