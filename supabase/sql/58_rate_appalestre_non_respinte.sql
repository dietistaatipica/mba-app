-- 58: le rate scadute importate da APPpalestre non sono "addebiti respinti": restano da pagare (il ritardo si vede dalla data). Dopo il 57.
update rate set stato = 'da_pagare' where stato = 'scaduta' and nota = 'Rata da APPpalestre' and riferimento_pagamento is null;
select 'ok' as esito, (select count(*) from rate where nota = 'Rata da APPpalestre' and stato <> 'pagata') as rate_appalestre_da_pagare;
