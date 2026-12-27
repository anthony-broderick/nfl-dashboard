// Sends the numbers in the "Scoring settings" form to the parameters in the Tableau chart.
// Each input's data-parameter matches a parameter name in the page's Tableau workbook
const viz = document.querySelector("tableau-viz");
const form = document.getElementById("scoring");
const status = document.getElementById("scoring-status");
const inputs = [...form.querySelectorAll("input")];
const STORAGE_KEY = viz.id.replace("rankings", "scoring");   // each page remembers its own

// What the chart is using now. It starts with the defaults
const applied = Object.fromEntries(inputs.map((i) => [i.dataset.parameter, i.defaultValue]));

// Bring back the settings this visitor used last time
let saved = {};
try { saved = JSON.parse(localStorage.getItem(STORAGE_KEY)) ?? {}; } catch { /* use the defaults */ }
for (const input of inputs) input.value = saved[input.dataset.parameter] ?? input.defaultValue;

let ready = false;
let busy = false;

async function apply() {
  if (!ready || busy) return;
  busy = true;
  try {
    let input;
    // Look again after each change, in case another number was edited meanwhile
    while ((input = inputs.find((i) => i.value !== "" && i.value !== applied[i.dataset.parameter]))) {
      const { value, dataset: { parameter } } = input;
      status.textContent = "Updating the chart...";
      await viz.workbook.changeParameterValueAsync(parameter, Number(value));
      applied[parameter] = value;
    }
    status.textContent = "";
  } catch (error) {
    console.error(error);
    status.textContent = "The chart couldn't be updated. Reload the page to try again.";
  } finally {
    busy = false;
  }
}

function save() {
  const values = inputs.filter((i) => i.value !== "").map((i) => [i.dataset.parameter, i.value]);
  try { localStorage.setItem(STORAGE_KEY, JSON.stringify(Object.fromEntries(values))); } catch { /* not saved */ }
  apply();
}

form.addEventListener("change", save);
form.addEventListener("submit", (event) => event.preventDefault());
form.addEventListener("reset", () => setTimeout(save));   // wait until the form has reset
viz.addEventListener("firstinteractive", () => { ready = true; apply(); });
