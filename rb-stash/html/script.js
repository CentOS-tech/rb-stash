let state = { open:false, mode:'open', stashId:null };

const app = document.getElementById('app');
const title = document.getElementById('title');
const subtitle = document.getElementById('subtitle');
const hint = document.getElementById('hint');
const input = document.getElementById('password');
const btnCancel = document.getElementById('cancel');
const btnSubmit = document.getElementById('submit');

function openUI(mode, stashId){
  state.open = true;
  state.mode = mode;
  state.stashId = stashId ?? null;

  app.classList.remove('hidden');
  input.value = '';
  hint.textContent = '';

  if(mode === 'create'){
    title.textContent = 'Skapa lösenord';
    subtitle.textContent = 'Minst 4 tecken';
  } else {
    title.textContent = 'Öppna stash';
    subtitle.textContent = 'Ange lösenord';
  }

  setTimeout(()=> input.focus(), 50);
}

function closeUI(){
  state.open = false;
  app.classList.add('hidden');
  input.value = '';
  hint.textContent = '';
}

async function post(name, data){
  const res = await fetch(`https://${GetParentResourceName()}/${name}`, {
    method:'POST',
    headers:{ 'Content-Type':'application/json; charset=UTF-8' },
    body: JSON.stringify(data || {})
  });
  return res.json().catch(()=> ({}));
}

btnCancel.addEventListener('click', async () => {
  await post('uiCancel', {});
  closeUI();
});

btnSubmit.addEventListener('click', async () => {
  const password = input.value || '';
  if(state.mode === 'create' && password.length < 4){
    hint.textContent = 'Lösenordet måste vara minst 4 tecken.';
    return;
  }
  await post('uiSubmit', { mode: state.mode, stashId: state.stashId, password });
  closeUI();
});

document.addEventListener('keydown', async (e) => {
  if(!state.open) return;
  if(e.key === 'Escape'){
    await post('uiCancel', {});
    closeUI();
  }
  if(e.key === 'Enter'){
    btnSubmit.click();
  }
});

window.addEventListener('message', (event) => {
  const data = event.data;
  if(!data || !data.action) return;
  if(data.action === 'open') {
    const mode = data.mode || 'open';
    const stashId = data.stashId ?? null;
    // Visa UI både för 'create' (sätt lösen) och 'open' (skriv lösen för att öppna)
    return openUI(mode, stashId);
  }
  if(data.action === 'close') closeUI();
});

// Safety: ensure UI starts hidden even if CSS changes
closeUI();

