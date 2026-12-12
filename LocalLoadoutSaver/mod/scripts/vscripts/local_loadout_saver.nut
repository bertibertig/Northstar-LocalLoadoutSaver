untyped
global function LocalLoadoutSaver_Init

// LocalLoadoutSaver
//
// Problem: Mit ns_auth_allow_insecure 1 bekommen Spieler, die per "connect <ip>" joinen,
// nur Platzhalter-Spielerdaten. Northstar speichert sie nie
// (ServerAuthenticationManager::WritePersistentData: "todo: write pdata to disk here").
//
// Loesung, zwei Teile:
//  1) HOST (SERVER-VM): speichert die Loadouts jedes Gastes pro UID in
//     R2Northstar/save_data/LocalLoadoutSaver/loadouts_<uid>.json und spielt sie beim
//     naechsten Joinen zurueck.
//  2) ACCOUNT-UEBERNAHME (optional, Mod auch beim Freund installiert):
//     - Im eigenen Hauptmenue laeuft beim Freund ein lokaler Lobby-Server mit seinen echten
//       Account-Daten. Dort exportiert der Mod seine Loadouts nach account_<uid>.json.
//     - Joint er per connect beim Host, schickt seine CLIENT-VM diese Werte per ClientCommand.
//     - Der Host uebernimmt sie, wenn sie sich seit dem letzten Mal geaendert haben
//       (sonst bleiben die auf dem Host gemachten Aenderungen erhalten).

const int PILOT_LOADOUT_COUNT = 10
const int TITAN_LOADOUT_COUNT = 10

const array<string> PILOT_FIELDS = [
	"name", "suit", "race", "execution",
	"primary", "primaryAttachment", "primaryMod1", "primaryMod2", "primaryMod3",
	"secondary", "secondaryMod1", "secondaryMod2", "secondaryMod3",
	"weapon3", "weapon3Mod1", "weapon3Mod2", "weapon3Mod3",
	"ordnance", "passive1", "passive2",
	"skinIndex", "camoIndex", "primarySkinIndex", "primaryCamoIndex",
	"secondarySkinIndex", "secondaryCamoIndex", "weapon3SkinIndex", "weapon3CamoIndex"
]

const array<string> TITAN_FIELDS = [
	"name", "titanClass", "primaryMod", "special", "antirodeo",
	"passive1", "passive2", "passive3", "passive4", "passive5", "passive6",
	"titanExecution", "skinIndex", "camoIndex", "decalIndex",
	"primarySkinIndex", "primaryCamoIndex", "isPrime",
	"primeSkinIndex", "primeCamoIndex", "primeDecalIndex", "showArmBadge"
]

const array<string> EXTRA_FIELDS = [
	"pilotSpawnLoadout.index",
	"titanSpawnLoadout.index",
	"activeTitanLoadoutIndex",
	"factionChoice",
	"activeCallingCardIndex",
	"activeCallsignIconIndex",
	"activeCallsignIconStyleIndex",
	"burnmeterSlot"
]

const string EMPTY_TOKEN = "-"
const int MAX_COMMAND_LENGTH = 400

struct
{
	array<string> keys          // alle gespeicherten Felder
	array<string> accountKeys   // Felder fuer die Account-Uebernahme (ohne Namen)

	// SERVER
	table<entity, bool> ready             // Laden abgeschlossen -> Speichern erlaubt
	table<entity, string> lastSaved       // zuletzt gespeichertes JSON (Aenderungserkennung)
	table<entity, bool> warnedProgression
	table<entity, table> storedAccount    // Account-Stand, der zuletzt uebernommen wurde
	table<entity, table> incomingAccount  // gerade empfangene Account-Werte
	table<entity, table> pendingAccount   // vollstaendig empfangen, wartet auf "ready"
	string lastExportJson
} file

void function LocalLoadoutSaver_Init()
{
	for ( int i = 0; i < PILOT_LOADOUT_COUNT; i++ )
		foreach ( string f in PILOT_FIELDS )
			file.keys.append( "pilotLoadouts[" + i + "]." + f )

	for ( int i = 0; i < TITAN_LOADOUT_COUNT; i++ )
		foreach ( string f in TITAN_FIELDS )
			file.keys.append( "titanLoadouts[" + i + "]." + f )

	foreach ( string f in EXTRA_FIELDS )
		file.keys.append( f )

	foreach ( string key in file.keys )
		if ( !LLS_KeyIsName( key ) )
			file.accountKeys.append( key )

	#if SERVER
		// Ausserhalb der Lobby wird beim Verlassen sofort gespeichert. In der Lobby laufen weder
		// Connect- noch Disconnect-Callbacks, deshalb erledigt der Watcher alles per Abfrage.
		AddCallback_OnClientDisconnected( LLS_SaveAndForget )
		AddClientCommandCallback( "lls_acc_begin", LLS_CC_AccountBegin )
		AddClientCommandCallback( "lls_acc", LLS_CC_AccountChunk )
		AddClientCommandCallback( "lls_acc_end", LLS_CC_AccountEnd )
		thread LLS_Watcher()
		print( "[LocalLoadoutSaver] Server geladen, " + file.keys.len() + " Felder pro Spieler" )
	#endif

	#if CLIENT
		thread LLS_ClientSendAccount()
	#endif
}

bool function LLS_KeyIsName( string key )
{
	return key.find( ".name" ) != null
}

// ===================================================================================
// SERVER
// ===================================================================================
#if SERVER

void function LLS_Watcher()
{
	float lastSave = 0.0
	while ( true )
	{
		wait 1.0

		// verschwundene Spieler aufraeumen
		array<entity> gone
		foreach ( entity p, bool r in file.ready )
			if ( !IsValid( p ) )
				gone.append( p )
		foreach ( entity p in gone )
			LLS_Forget( p )

		bool doSave = Time() - lastSave >= max( 1.0, GetConVarFloat( "ns_loadoutsaver_interval" ) )
		if ( doSave )
			lastSave = Time()

		foreach ( entity player in GetPlayerArray() )
		{
			if ( !IsValid( player ) || player.IsBot() || !player.hasConnected )
				continue

			// eigener Account (Host bzw. Freund im eigenen Hauptmenue) -> exportieren
			if ( NSIsPlayerLocalPlayer( player ) )
			{
				if ( doSave )
					LLS_ExportLocalAccount( player )
				continue
			}

			if ( !LLS_IsHandledPlayer( player ) )
				continue

			if ( !( player in file.ready ) )
			{
				LLS_BeginPlayer( player )  // neu -> laden + wiederherstellen
				continue
			}

			if ( file.ready[ player ] && player in file.pendingAccount )
				LLS_ApplyPendingAccount( player )

			if ( doSave )
				LLS_Save( player )         // bekannt -> Aenderungen speichern
		}
	}
}

bool function LLS_IsHandledPlayer( entity player )
{
	if ( !IsValid( player ) || player.IsBot() )
		return false
	if ( GetConVarInt( "ns_loadoutsaver_mode" ) == 0 )
		return false
	if ( NSIsPlayerLocalPlayer( player ) ) // Host hat echte Masterserver-Daten
		return false
	return player.GetUID() != "" && player.GetUID() != "0"
}

string function LLS_FileName( entity player )
{
	return "loadouts_" + player.GetUID() + ".json"
}

table function LLS_ReadValues( entity player, array<string> keys )
{
	table data = {}
	foreach ( string key in keys )
	{
		try
		{
			var value = player.GetPersistentVar( key )
			if ( value != null )
				data[ key ] <- value
		}
		catch ( ex ) {}
	}
	return data
}

// ---------- Export des eigenen Accounts (laeuft auf dem eigenen lokalen Server) ----------

void function LLS_ExportLocalAccount( entity player )
{
	if ( GetConVarInt( "ns_loadoutsaver_export" ) == 0 )
		return
	if ( player.GetUID() == "" || player.GetUID() == "0" )
		return

	table data = LLS_ReadValues( player, file.accountKeys )
	string json = EncodeJSON( data )
	if ( json == file.lastExportJson )
		return

	NSSaveJSONFile( "account_" + player.GetUID() + ".json", data )
	file.lastExportJson = json
	print( "[LocalLoadoutSaver] eigene Account-Loadouts exportiert (" + player.GetUID() + ")" )
}

// ---------- Gaeste: laden, wiederherstellen, speichern ----------

void function LLS_BeginPlayer( entity player )
{
	file.ready[ player ] <- false
	string fileName = LLS_FileName( player )

	if ( !NSDoesFileExist( fileName ) )
	{
		print( "[LocalLoadoutSaver] keine gespeicherten Loadouts fuer " + player.GetPlayerName() + " (" + player.GetUID() + ")" )
		file.ready[ player ] <- true
		return
	}

	NSLoadJSONFile( fileName,
		void function( table data ) : ( player )
		{
			if ( !IsValid( player ) || !( player in file.ready ) )
				return

			if ( "account" in data )
				file.storedAccount[ player ] <- expect table( data.account )

			if ( "loadout" in data )
			{
				if ( GetConVarInt( "ns_loadoutsaver_mode" ) == 2 && player.GetPersistentVarAsInt( "xp" ) != 0 )
					print( "[LocalLoadoutSaver] " + player.GetPlayerName() + " hat bereits echte Daten, nichts wiederhergestellt" )
				else
					LLS_Apply( player, expect table( data.loadout ), "gespeicherte Loadouts" )
			}

			file.ready[ player ] <- true
		},
		void function() : ( player )
		{
			print( "[LocalLoadoutSaver] Datei konnte nicht gelesen werden, wird beim naechsten Speichern ersetzt" )
			if ( IsValid( player ) && player in file.ready )
				file.ready[ player ] <- true
		}
	)
}

void function LLS_Apply( entity player, table data, string what )
{
	int applied = 0
	int failed = 0
	foreach ( string key in file.keys )
	{
		if ( !( key in data ) )
			continue

		var value = data[ key ]
		if ( value == null )
			continue

		try
		{
			// Typ an das Persistenz-Feld anpassen (JSON/ClientCommand liefern ggf. float/string)
			var current = player.GetPersistentVar( key )
			if ( type( current ) == "int" )
			{
				if ( type( value ) == "string" )
					value = value == EMPTY_TOKEN ? 0 : value.tointeger()
				else
					value = value.tointeger()
			}
			else if ( type( current ) == "bool" )
			{
				value = ( value == true || value == "1" || value == "true" )
			}
			else if ( type( value ) == "string" && value == EMPTY_TOKEN )
			{
				value = ""
			}

			if ( current != value )
				player.SetPersistentVar( key, value )
			applied++
		}
		catch ( ex )
		{
			failed++
		}
	}

	LLS_RefreshClient( player )
	print( "[LocalLoadoutSaver] " + what + " fuer " + player.GetPlayerName() + " (" + player.GetUID() + "): " + applied + " Werte gesetzt, " + failed + " fehlgeschlagen" )
}

// aktive Loadouts + Client-Cache/Modelle aktualisieren, damit Menue und naechster Spawn stimmen
void function LLS_RefreshClient( entity player )
{
	try
	{
		int pilotIndex = player.GetPersistentVarAsInt( "pilotSpawnLoadout.index" )
		int titanIndex = player.GetPersistentVarAsInt( "titanSpawnLoadout.index" )

		foreach ( string f in PILOT_FIELDS )
			player.SetPersistentVar( "activePilotLoadout." + f, player.GetPersistentVar( "pilotLoadouts[" + pilotIndex + "]." + f ) )
		foreach ( string f in TITAN_FIELDS )
			player.SetPersistentVar( "activeTitanLoadout." + f, player.GetPersistentVar( "titanLoadouts[" + titanIndex + "]." + f ) )

		player.p.pilotLoadoutChanged = true
		player.p.titanLoadoutChanged = true
		player.p.pilotModelNeedsUpdate = pilotIndex
		player.p.titanModelNeedsUpdate = titanIndex
		thread UpdateCachedLoadouts()
	}
	catch ( ex )
	{
		print( "[LocalLoadoutSaver] Client-Aktualisierung fehlgeschlagen: " + ex )
	}
}

void function LLS_Save( entity player )
{
	if ( !IsValid( player ) || !( player in file.ready ) || !file.ready[ player ] )
		return

	// Mit Northstar-Progression werden "gesperrte" Items der Platzhalter-Daten (Level 1)
	// zurueckgesetzt -> diesen Zustand nicht ueber das gespeicherte Loadout schreiben.
	if ( ProgressionEnabledForPlayer( player ) )
	{
		if ( !( player in file.warnedProgression ) )
		{
			file.warnedProgression[ player ] <- true
			print( "[LocalLoadoutSaver] " + player.GetPlayerName() + " hat Progression an -> Speichern pausiert" )
			try
			{
				Chat_ServerPrivateMessage( player, "LocalLoadoutSaver: Bitte Northstar-Progression ausschalten, sonst werden deine Loadouts hier nicht gespeichert.", false )
			}
			catch ( ex ) {}
		}
		return
	}

	table loadout = LLS_ReadValues( player, file.keys )
	table out = { loadout = loadout }
	if ( player in file.storedAccount )
		out.account <- file.storedAccount[ player ]

	string json = EncodeJSON( out )
	if ( player in file.lastSaved && file.lastSaved[ player ] == json )
		return

	NSSaveJSONFile( LLS_FileName( player ), out )
	file.lastSaved[ player ] <- json
	print( "[LocalLoadoutSaver] Loadouts von " + player.GetPlayerName() + " (" + player.GetUID() + ") gespeichert" )
}

void function LLS_SaveAndForget( entity player )
{
	LLS_Save( player )
	LLS_Forget( player )
}

void function LLS_Forget( entity player )
{
	if ( player in file.ready )
		delete file.ready[ player ]
	if ( player in file.lastSaved )
		delete file.lastSaved[ player ]
	if ( player in file.warnedProgression )
		delete file.warnedProgression[ player ]
	if ( player in file.storedAccount )
		delete file.storedAccount[ player ]
	if ( player in file.incomingAccount )
		delete file.incomingAccount[ player ]
	if ( player in file.pendingAccount )
		delete file.pendingAccount[ player ]
}

// ---------- Account-Uebernahme: Empfang vom Client ----------

bool function LLS_CC_AccountBegin( entity player, array<string> args )
{
	if ( !LLS_IsHandledPlayer( player ) || GetConVarInt( "ns_loadoutsaver_accept_account" ) == 0 )
		return true
	file.incomingAccount[ player ] <- {}
	return true
}

// lls_acc <startIndex> <wert> <wert> ...
bool function LLS_CC_AccountChunk( entity player, array<string> args )
{
	if ( !( player in file.incomingAccount ) || args.len() < 2 )
		return true

	int start = args[ 0 ].tointeger()
	table incoming = file.incomingAccount[ player ]
	for ( int i = 1; i < args.len(); i++ )
	{
		int keyIndex = start + i - 1
		if ( keyIndex < 0 || keyIndex >= file.accountKeys.len() )
			break
		incoming[ file.accountKeys[ keyIndex ] ] <- args[ i ]
	}
	return true
}

// lls_acc_end <anzahl>
bool function LLS_CC_AccountEnd( entity player, array<string> args )
{
	if ( !( player in file.incomingAccount ) )
		return true

	table incoming = file.incomingAccount[ player ]
	delete file.incomingAccount[ player ]

	int expected = args.len() > 0 ? args[ 0 ].tointeger() : -1
	if ( incoming.len() != expected || expected != file.accountKeys.len() )
	{
		print( "[LocalLoadoutSaver] Account-Daten von " + player.GetPlayerName() + " unvollstaendig (" + incoming.len() + "/" + expected + "), verworfen" )
		return true
	}

	file.pendingAccount[ player ] <- incoming
	return true
}

bool function LLS_TablesEqual( table a, table b )
{
	if ( a.len() != b.len() )
		return false
	foreach ( k, v in a )
		if ( !( k in b ) || string( b[ k ] ) != string( v ) )
			return false
	return true
}

void function LLS_ApplyPendingAccount( entity player )
{
	table account = file.pendingAccount[ player ]
	delete file.pendingAccount[ player ]

	// Nur uebernehmen, wenn sich die Account-Loadouts seit dem letzten Mal geaendert haben.
	// Sonst gewinnen die Aenderungen, die der Gast hier auf dem Host gemacht hat.
	if ( player in file.storedAccount && LLS_TablesEqual( file.storedAccount[ player ], account ) )
	{
		print( "[LocalLoadoutSaver] Account-Loadouts von " + player.GetPlayerName() + " unveraendert, Host-Stand bleibt" )
		return
	}

	LLS_Apply( player, account, "Account-Loadouts" )
	file.storedAccount[ player ] <- account
	if ( player in file.lastSaved )
		delete file.lastSaved[ player ] // sofort neu speichern
	LLS_Save( player )

	try
	{
		Chat_ServerPrivateMessage( player, "LocalLoadoutSaver: Loadouts von deinem Account uebernommen.", false )
	}
	catch ( ex ) {}
}

#endif // SERVER

// ===================================================================================
// CLIENT (beim Freund): exportierte Account-Loadouts an den Host schicken
// ===================================================================================
#if CLIENT

void function LLS_ClientSendAccount()
{
	// kurz warten, bis Verbindung und Spieler stehen
	wait 4.0

	entity player = GetLocalClientPlayer()
	if ( !IsValid( player ) )
		return

	string uid = NSGetLocalPlayerUID()
	if ( uid == "" )
		return

	string fileName = "account_" + uid + ".json"
	if ( !NSDoesFileExist( fileName ) )
		return

	NSLoadJSONFile( fileName,
		void function( table data )
		{
			thread LLS_ClientSendTable( data )
		}
	)
}

string function LLS_Token( var value )
{
	if ( value == null )
		return EMPTY_TOKEN
	string s = string( value )
	if ( s == "" )
		return EMPTY_TOKEN
	// Werte sind Enum-Namen oder Zahlen; sicherheitshalber Leer-/Sonderzeichen ersetzen
	s = StringReplace( s, " ", "_", true )
	s = StringReplace( s, ";", "_", true )
	s = StringReplace( s, "\"", "_", true )
	return s
}

void function LLS_ClientSendTable( table data )
{
	entity player = GetLocalClientPlayer()
	if ( !IsValid( player ) )
		return

	array<string> values
	foreach ( string key in file.accountKeys )
		values.append( key in data ? LLS_Token( data[ key ] ) : EMPTY_TOKEN )

	player.ClientCommand( "lls_acc_begin" )
	wait 0.15

	int i = 0
	while ( i < values.len() )
	{
		string cmd = "lls_acc " + i
		int start = i
		while ( i < values.len() && ( cmd.len() + values[ i ].len() + 1 < MAX_COMMAND_LENGTH || i == start ) )
		{
			cmd += " " + values[ i ]
			i++
		}

		if ( !IsValid( player ) )
			return
		player.ClientCommand( cmd )
		wait 0.15 // weit unter sv_quota_stringcmdspersecond (60)
	}

	player.ClientCommand( "lls_acc_end " + values.len() )
	print( "[LocalLoadoutSaver] Account-Loadouts an Server geschickt (" + values.len() + " Werte)" )
}

#endif // CLIENT
