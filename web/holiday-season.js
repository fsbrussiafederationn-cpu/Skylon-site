{
  const today = new Date();
  document.documentElement.classList.toggle('holiday-season',
    today.getMonth() === 11 || (today.getMonth() === 0 && today.getDate() <= 14));
}
