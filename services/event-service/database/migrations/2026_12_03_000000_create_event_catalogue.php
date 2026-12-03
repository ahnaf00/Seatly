<?php

declare(strict_types=1);

use Illuminate\Database\Migrations\Migration;
use Illuminate\Database\Schema\Blueprint;
use Illuminate\Support\Facades\DB;
use Illuminate\Support\Facades\Schema;

return new class () extends Migration {
    public function up(): void
    {
        Schema::create('venues', function (Blueprint $table): void {
            $table->id();
            $table->string('name');
            $table->string('city');
            $table->timestampsTz(6);
        });

        Schema::create('events', function (Blueprint $table): void {
            $table->id();
            $table->foreignId('venue_id')->constrained();
            $table->string('title');
            $table->timestampTz('starts_at', 6);
            $table->integer('price_minor');
            $table->char('currency', 3);
            $table->enum('status', ['DRAFT', 'ON_SALE', 'CLOSED']);
            $table->timestampsTz(6);
        });

        Schema::create('seats', function (Blueprint $table): void {
            $table->id();
            $table->foreignId('venue_id')->constrained();
            $table->string('section');
            $table->string('row_label');
            $table->string('seat_number');
            $table->unique(['venue_id', 'section', 'row_label', 'seat_number']);
            $table->timestampsTz(6);
        });

        Schema::create('seat_holds', function (Blueprint $table): void {
            $table->uuid('id')->primary();
            $table->foreignId('event_id')->constrained();
            $table->foreignId('seat_id')->constrained();
            $table->uuid('booking_id')->unique();
            $table->enum('status', ['HELD', 'SOLD', 'RELEASED', 'EXPIRED']);
            $table->timestampTz('expires_at', 6);
            $table->index(['status', 'expires_at']);
            $table->timestampsTz(6);
        });

        DB::statement("CREATE UNIQUE INDEX seat_holds_active_claim ON seat_holds (event_id, seat_id)
            WHERE status IN ('HELD','SOLD')");
    }

    public function down(): void
    {
        Schema::dropIfExists('seat_holds');
        Schema::dropIfExists('seats');
        Schema::dropIfExists('events');
        Schema::dropIfExists('venues');
    }
};
