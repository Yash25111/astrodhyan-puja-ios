# Professional Puja Experts

The iOS Home screen shows **Talk with Experts** between Special Pujas and Puja List.
`PujaRepository.home` fetches `getPujaHomePageData`, then `PujaHomeData.fromJson`
reads `data.experts`. `PujaBloc` passes the list through `PujaState.experts`
to `ExpertConsultationEntry`. The numbered `Home experts` comments trace this
flow from the request to the cards and the selected profile.

**Connect** opens that expert's profile. **View All** opens the searchable
directory. If no valid cards arrive, the original directory shortcut stays
available. Home cards show the expert's photo, name and an outlined Connect
button. Live availability appears in the directory and on the profile.

Selecting an expert opens their profile from `/api/user/experts/{id}`, with
availability and rates for Chat and Call.
Either contact button opens Your details, where the user can select a saved
birth profile or add and delete profiles. The first form pre-fills the signed-in
name and asks for date and time of birth and a birth location from search.
Starting the first consultation saves the completed profile. Add profile can
save another profile before starting a consultation. Profiles are stored in
SharedPreferences under the signed-in account ID. The socket request includes
`user_name`, `name`, `lat`, `lon`, `location`, `dob`, and `tob` in the reference app's
format. Connected chat also sends the submitted profile as its first message.
The app opens one Socket.IO connection when restoring a signed-in account
or after a successful login. Chat and Call routes each create a
`ConsultationCubit` and reuse that socket. Registration runs again
after a reconnect, and signing out closes the socket.

The directory and profile listen for `astrologer_status_update` and
`expert_status_update`. Partial channel updates preserve the other channel.
Busy and offline states disable the contact buttons, and status is checked
again when the details form is submitted. Session timers show `HH:MM:SS`.

- `domain/` defines experts, messages, session phases, and voice credentials.
- `data/` adapts the authenticated REST API, shared Socket.IO protocol, and Agora.
- `application/` handles session state, message delivery, time limits, and cleanup.
- `presentation/` contains the reusable session UI and chat and voice widgets.

## Central endpoint configuration

All application API routes, server origins, socket address, image upload URL,
location provider URL, and external links are defined in
`lib/core/network/api_endpoints.dart`. Repositories and services reference
`ApiEndpoints` rather than declaring their own URLs. Dynamic Puja, transaction,
expert profile and consultation-account URL builders also live in that file.
Consultation REST and the socket follow `ApiEndpoints.appOrigin` and
`ApiEndpoints.baseUrl`. `PUJA_EXPERT_DIRECTORY_URL` and `PUJA_EXPERT_IMAGE_UPLOAD_URL`
remain available for directory and image-upload overrides.

## iOS build configuration

The iOS build uses `/api/user/experts/` on the app server by default. It lists active human
experts across all skills and uses the backend's availability, rates, and photos.
Set `PUJA_EXPERT_DIRECTORY_URL` to use a dedicated HTTPS directory.

The socket uses the app server from `ApiEndpoints.baseUrl`. Its REST prefix
(`/api`) is removed before the Socket.IO connection, which uses the centralized
`ApiEndpoints.socketIoPath`. Changing the base URL also changes the socket host.
The configured app origin may use HTTP for consultations, uploads and photos.
Independent service and image hosts require HTTPS. The old independent socket-server environment override is no longer used.
Hot restart the app after changing the base URL so the app-scoped socket is
created with the updated server address.
Chat photos use `POST /api/media/upload` by default. Set
`PUJA_EXPERT_IMAGE_UPLOAD_URL` to point to a different upload endpoint.
The app sends a multipart `file` part and `name` field, then sends the
returned app-server or HTTPS URL as an image message.

## Debug logs

Look for `[PujaExperts]` in the Flutter debug console. The App, Socket, Session,
Directory, and Voice tags trace startup, registration, reconnect attempts, incoming
events, chat delivery, Agora connection state, and call cleanup. Logs include
event names and status. The debug console also prints the complete directory API
response body under `API Response`, with continuation lines for large responses.

## Directory and session contract

The directory accepts an array of rows, `data` containing the array, or an
`experts` array at the top level or inside `data`.

```json
{
  "data": {
    "experts": [
      {
        "expert_id": "expert-account-id",
        "name": "Expert display name",
        "image_url": "https://your-api.example.com/images/expert.jpg",
        "chat_available": true,
        "voice_available": true,
        "chat_rate": 0,
        "voice_rate": 20
      }
    ]
  }
}
```

Availability and rates are optional. Provide rates in INR per minute when the
server charges. The server owns session eligibility, billing, and time limits.
The app sends `free` for an explicit zero rate and `paid` for regular sessions.
It includes the submitted form values for both session types. Server rejection messages
are shown on the session screen and in the debug log.

The transport uses the shared server's existing participant ID key and
`initiate_call`, `call_initiated`, `call_connected`, and `call_ended` events.
Chat uses `send_message`, `receive_message`, and the typing events. An outgoing
message is confirmed by a Socket.IO acknowledgement or an echo with the same
`client_message_id`. A server without either can still deliver the message
without a delivery label in the UI. Internal delivery state still tracks
acknowledgements and explicit failures. Confirmed user messages show a double tick.

Agora receives its credentials from the session events. `call_connected` may
include `maximum_minutes` for the consultation countdown. iOS microphone
permission and background audio are configured in Runner. Consultations start
from the app. Live messages stay visible after the session ends, and saved
conversations can be reopened through Chat history in the expert directory.


## Wallet and saved conversations

The Puja Experts app bar has shortcuts to User wallet and Chat history. The
wallet shortcut shows the available balance when it loads.
The account repository reuses `ExpertDirectory.http`, so requests use the same
stored bearer token, token refresh handling, timeouts and full debug response
logging as the rest of the app. Account endpoints share the expert directory's
host and API prefix:

- `GET /api/user/transactions/walletHistory?page=1`: current balance and activity.
- `GET /api/user/chat/getUserChats?page=1`: saved conversations with experts.
- `GET /api/user/chat/chatList?astrologer_id=<id>&page=1`: saved messages. The query
  parameter is the existing backend protocol; user-facing labels use Puja Expert.
- `GET /api/user/recharge_offers`: recharge amounts, bonuses, GST and minimum.
- `POST /api/user/transactions/recharge`: creates an order using `amount` and
  `offerId`; custom amounts send an empty offer ID, matching the reference app.

`domain/expert_account.dart` defines account records and pagination.
`data/expert_account_repository.dart` maps the reference API responses.
`presentation/expert_account_widgets.dart` shares account shortcuts, the wallet
balance card, formatting,
refresh, retry, deduplication and pagination across the account screens.
`presentation/consultation_message_bubble.dart` is shared by live and saved chat.
Messages typed as audio or voice play from their URL inside live chat and saved
transcripts. Each conversation plays one recording at a time.
Saved transcripts group messages by their displayed calendar day. Today and Yesterday
appear once per group; older groups use `dd MMM yyyy`. Each message retains its
time inside the bubble. Groups stay together across pagination, and reading a
saved conversation does not start a paid session.

`expert_wallet_screen.dart` opens `expert_recharge_screen.dart` for recharge.
The recharge screen reuses the existing `PaymentService` and iOS Razorpay plugin.
The server's GST, bonus, final payment and wallet credit are displayed before
native checkout. The existing Razorpay key is used by default; deployments can
set `PUJA_EXPERT_RAZORPAY_KEY` when their consultation payment account differs.
Wallet credit relies on server confirmation, as in the reference app; a checkout
success triggers a balance refresh without adding a calculated local credit.
Pull to refresh wallet activity to check a delayed payment confirmation.

Wallet balance also refreshes when returning to the directory from an expert
profile or wallet screen and when the app resumes. Errors retain previously
loaded activity and provide retry; unavailable balances never appear as zero.
No Android configuration or native Android code is needed for these screens.


Chat bubbles share a compact design using the app's primary and surface colors, tails and timestamps in live
chat and saved history. Sending and unconfirmed text labels are hidden; explicit
failures retain an error icon. The composer and its controls use one tap region,
so sending from the button or keyboard keeps editing active. A tap outside the
composer dismisses the keyboard. Chat requests and voice calls use the full
calling layout without an app bar and have a red telephone hang-up control.


## Puja recommendation messages

Messages beginning with `astrodhyaanpuja******#####@@@@%%%%` render as Puja
recommendation bubbles in live chat and saved transcripts. The reference app's
optional `#$%#$@##` marker and `type:puja/` field format are supported:

```text
astrodhyaanpuja******#####@@@@%%%%type:puja/name:Rudra Abhishek,price:1499,actualPrice:1199,id:puja-id,image:https://example.com/puja.jpg,location:Varanasi,isPopular:true
```

`data/puja_message_parser.dart` converts this payload into the existing `Puja`
model. It preserves commas in names/locations and colons in image URLs, and
validates the ID, name and prices before making the recommendation tappable.
`presentation/puja_message_content.dart` reuses the catalog's `PujaListCard`,
app colors and existing details route. The image, title, payable price and
location appear in the card; popular status and a supplied date are also shown.
Tapping the card or View Puja opens the catalog details using the message's Puja
ID. Invalid payloads show Puja information unavailable instead of protocol text.
The original message stays unchanged in session state and saved history.


## Birth location search

The details form requires a selected birth location rather than typed latitude
and longitude. `presentation/location_search_screen.dart` performs an explicit
search and returns one `LocationResult`, keeping its display name and coordinates
together. The selected display name is included in the socket request's
`location` field and the first chat message as `Location: ...`.

The reusable app service is `lib/services/location_search_service.dart`, and its
result model is `lib/data/models/location_result.dart`. Call
`LocationSearchService.searchLocations(query)` from other forms as needed.
It uses the supplied Nominatim search endpoint, Indian results, JSON address
information, five results, and a Professional Puja Experts User-Agent. Its client
sends no app authentication token. Errors, empty searches and retries stay in
the picker, and invalid coordinates cannot be selected.

Public Nominatim forbids autocomplete, so only Search or the keyboard's search
action sends requests. The picker displays linked OpenStreetMap attribution.
The shared service serializes requests with a one-second interval, deduplicates
in-flight searches and caches up to 50 query results. The public service's usage
limit applies to the aggregate traffic of the deployment, so larger deployments
need a central proxy/provider with an appropriate quota. Hosts can replace
`LocationSearchService.defaultService` from runtime configuration with an
instance using their proxy endpoint. See the provider's current policy:
https://operations.osmfoundation.org/policies/nominatim/
