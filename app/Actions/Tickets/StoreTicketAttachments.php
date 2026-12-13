<?php

namespace App\Actions\Tickets;

use App\Models\Ticket;
use App\Models\User;
use Illuminate\Http\UploadedFile;
use Illuminate\Support\Facades\DB;
use Illuminate\Support\Facades\Storage;
use RuntimeException;
use Throwable;

class StoreTicketAttachments
{
    /**
     * Store the uploaded files on the private disk and attach them to the ticket.
     * The files were validated before (type, size, number): see AttachmentRules.
     *
     * Either every file is stored and recorded, or none is: a file the disk refused
     * never leaves a record pointing nowhere.
     *
     * @param  array<int, UploadedFile>  $files
     */
    public function handle(Ticket $ticket, User $uploader, array $files): void
    {
        $disk = config('tickets.attachments.disk');
        $written = [];

        try {
            DB::transaction(function () use ($ticket, $uploader, $files, $disk, &$written): void {
                foreach ($files as $file) {
                    // store() names the file with a random hash and an extension taken from its
                    // real content: the name sent by the browser never reaches the disk.
                    $path = $file->store("tickets/{$ticket->id}", $disk);

                    // store() answers false, without an exception, when the disk refuses the file.
                    if ($path === false) {
                        throw new RuntimeException("The attachment could not be written on the disk [{$disk}].");
                    }

                    $written[] = $path;

                    $ticket->attachments()->create([
                        'user_id' => $uploader->id,
                        'original_name' => $this->displayName($file),
                        'path' => $path,
                        'mime_type' => (string) $file->getMimeType(),
                        'size' => (int) $file->getSize(),
                    ]);
                }
            });
        } catch (Throwable $exception) {
            // The records are rolled back: the files already written go too.
            Storage::disk($disk)->delete($written);

            throw $exception;
        }
    }

    /**
     * The name shown in the application: no directory, no control character, bounded length.
     */
    private function displayName(UploadedFile $file): string
    {
        $name = basename(str_replace('\\', '/', $file->getClientOriginalName()));
        $name = trim((string) preg_replace('/[\x00-\x1F\x7F]/u', '', $name));

        return $name === '' ? 'fichier' : mb_substr($name, -150);
    }
}
